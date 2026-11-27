#!/bin/bash
# experiment.sh NAME [SECONDS]: build the tree as it stands, serve it on 9063, capture a fit into capture-NAME, analyse.
cd /home/daug/dev/dolly/work/dh-ui || exit 1
E=/home/daug/dev/dolly/work/dh-ui/build/dh-ui-evidence
unset DISPLAY
systemctl --user stop dolly-dh-ui-exp 2>/dev/null; systemctl --user reset-failed dolly-dh-ui-exp 2>/dev/null
(DOLLY_IMAGE_JOBS=1 DOLLY_BUILD_IMAGES=deep-hedger,default /home/daug/dev/dolly/work/slot.sh build npm run image) > $E/image-$1.log 2>&1 </dev/null
grep -q "snapshots took" $E/image-$1.log || { echo "build failed"; grep -n "rror" $E/image-$1.log | head -5; exit 1; }
systemd-run --user --unit dolly-dh-ui-exp -q --setenv=PATH="$PATH" --setenv=HOME="$HOME" --setenv=DOLLY_PORT=9063 --working-directory=/home/daug/dev/dolly/work/dh-ui node scripts/serve-checkout.mjs deep-hedger
sleep 6
REPLAY=${REPLAY:-$E/capture-units/chain.json,$E/history/aapl-2012-2026.json} PORT=9063 $E/gpu-run.sh $E/capture.mjs $E/capture-$1 ${2:-480} > $E/capture-$1.log 2>&1 </dev/null
systemctl --user stop dolly-dh-ui-exp
python3 $E/needles.py $E/capture-$1
python3 $E/analyse.py $E/capture-$1 > $E/analyse-$1.log 2>&1
sed -n 2p $E/analyse-$1.log | cut -c1-260; sed -n '8p;12p;18p;20p' $E/analyse-$1.log | cut -c1-215; grep "calls:\|puts:" $E/analyse-$1.log
python3 $E/smile.py $E/capture-$1 > $E/smile-$1.log 2>&1
sed -n 3,10p $E/smile-$1.log | cut -c1-150; sed -n '/days by period/,$p' $E/smile-$1.log
echo done $(date +%H:%M)
