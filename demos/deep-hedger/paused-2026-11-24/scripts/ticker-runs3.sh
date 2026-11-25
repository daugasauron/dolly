#!/bin/bash
# ticker-runs3.sh VARIANTS... (base, b, s: B and a start where the last days left the state, s0: the model as it is and that start, m: B with the state's numbers read off by moments): the model as it is and with B (a day near the stock's own days: Student's law
# with the history's degrees of freedom), each built once, then a fit of each replayed name, stock cost half a tick.
# NAMES="GOOG:GOOG:0.14 ..." overrides the list (folder:symbol:cost in bp); DATA the folder the names are in.
cd /home/daug/dev/dolly/work/dh-ui || exit 1
E=/home/daug/dev/dolly/work/dh-ui/build/dh-ui-evidence
DATA=${DATA:-$E/tickers}
TAG=${TAG:-t2}
NAMES=${NAMES:-"GOOG:GOOG:0.14 BAC:BAC:0.89 F:F:3.37 TOYOTA:TOYOTA:1.51 AAPL-0612:AAPL:0.17 SPY:SPY:0.07"}
unset DISPLAY
for variant in "$@"; do
  case $variant in base) gui=dh-gui.head.cpp fit=dh-fit.head.mojo ;; b) gui=dh-gui.tails.cpp fit=dh-fit.t1.mojo ;; s) gui=dh-gui.start.cpp fit=dh-fit.start.mojo ;; s0) gui=dh-gui.start.cpp fit=dh-fit.basestart.mojo ;; m) gui=dh-gui.moments.cpp fit=dh-fit.t1.mojo ;; t) gui=dh-gui.tails.cpp fit=dh-fit.t1tick.mojo ;; *) echo "no variant $variant"; exit 1 ;; esac
  cp --remove-destination $E/edits/$gui demos/deep-hedger/dh-gui.cpp; cp --remove-destination $E/edits/$fit demos/deep-hedger/dh-fit.mojo
  systemctl --user stop dolly-dh-ui-exp 2>/dev/null; systemctl --user reset-failed dolly-dh-ui-exp 2>/dev/null
  (DOLLY_IMAGE_JOBS=1 DOLLY_BUILD_IMAGES=deep-hedger,default nice -n 10 /home/daug/dev/dolly/work/slot.sh build npm run image) > $E/image-$TAG-$variant.log 2>&1 </dev/null
  grep -q "snapshots took" $E/image-$TAG-$variant.log || { echo "build $variant failed"; exit 1; }
  systemd-run --user --unit dolly-dh-ui-exp -q --setenv=PATH="$PATH" --setenv=HOME="$HOME" --setenv=DOLLY_PORT=9063 --working-directory=/home/daug/dev/dolly/work/dh-ui node scripts/serve-checkout.mjs deep-hedger
  sleep 6
  for entry in $NAMES; do
    IFS=: read folder symbol cost <<< "$entry"
    out=$E/capture-$TAG-$folder-$variant
    rm -rf $out
    SYMBOL=$symbol COST=$cost REPLAY=$DATA/$folder/chain.json,$DATA/$folder/history.json PORT=9063 $E/gpu-run.sh $E/capture.mjs $out 480 > $out.log 2>&1 </dev/null
    if [ -s $out/fit.out ] && [ -s $out/chain.txt ]; then result=fitted; else result=FAILED; fi
    echo "$folder $variant $result $(date +%H:%M)"
  done
  systemctl --user stop dolly-dh-ui-exp
done
# The tree as committed again.
git checkout demos/deep-hedger/dh-gui.cpp demos/deep-hedger/dh-fit.mojo demos/deep-hedger/Dollyfile-deep-hedger demos/deep-hedger/Dollyfile-deep-hedger-build
echo finished $(date +%H:%M)
