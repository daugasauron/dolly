#!/usr/bin/env bash
# The Firefox tour on a display of its own, holding the GPU lock for the run.
cd /home/daug/dev/dolly/work/dh-ui
unset DISPLAY
flock /home/daug/dev/dolly/work/.slots/gpu.lock bash -c '
  Xvfb :153 -screen 0 1920x1080x24 -nolisten tcp > /dev/null 2>&1 </dev/null &
  xvfb=$!
  sleep 1
  DISPLAY=:153 systemd-run --user --scope -q -p MemoryMax=12G -p MemorySwapMax=0 node build/dh-ui-evidence/firefox-tour.mjs /home/daug/dev/dolly/work/dh-ui/build/dh-ui-evidence/firefox-1 </dev/null
  status=$?
  kill $xvfb
  exit $status'
