#!/bin/bash
# The model as it is and with B (a day near the stock's own days), on each saved name: two builds, a fit a name each.
cd /home/daug/dev/dolly/work/dh-ui || exit 1
E=/home/daug/dev/dolly/work/dh-ui/build/dh-ui-evidence
unset DISPLAY
for variant in "base dh-gui.head.cpp dh-fit.head.mojo" "b dh-gui.tails.cpp dh-fit.t1.mojo"; do
  set -- $variant
  cp $E/edits/$2 demos/deep-hedger/dh-gui.cpp; cp $E/edits/$3 demos/deep-hedger/dh-fit.mojo
  systemctl --user stop dolly-dh-ui-exp 2>/dev/null; systemctl --user reset-failed dolly-dh-ui-exp 2>/dev/null
  (DOLLY_IMAGE_JOBS=1 DOLLY_BUILD_IMAGES=deep-hedger,default /home/daug/dev/dolly/work/slot.sh build npm run image) > $E/image-t-$1.log 2>&1 </dev/null
  grep -q "snapshots took" $E/image-t-$1.log || { echo "build $1 failed"; exit 1; }
  systemd-run --user --unit dolly-dh-ui-exp -q --setenv=PATH="$PATH" --setenv=HOME="$HOME" --setenv=DOLLY_PORT=9063 --working-directory=/home/daug/dev/dolly/work/dh-ui node scripts/serve-checkout.mjs deep-hedger
  sleep 6
  for name in "$@"; do :; done
  for name in GOOG BAC F TOYOTA; do
    REPLAY=$E/tickers/$name/chain.json,$E/tickers/$name/history.json PORT=9063 $E/gpu-run.sh $E/capture.mjs $E/capture-t-$name-$1 480 > $E/capture-t-$name-$1.log 2>&1 </dev/null
    python3 $E/analyse.py $E/capture-t-$name-$1 > $E/analyse-t-$name-$1.log 2>&1
    python3 $E/smile.py $E/capture-t-$name-$1 > $E/smile-t-$name-$1.log 2>&1
    echo "$name $1 $(ls $E/capture-t-$name-$1 | tr '\n' ' ') $(date +%H:%M)"
  done
  systemctl --user stop dolly-dh-ui-exp
done
cp $E/edits/dh-gui.head.cpp demos/deep-hedger/dh-gui.cpp; cp $E/edits/dh-fit.head.mojo demos/deep-hedger/dh-fit.mojo
echo finished
