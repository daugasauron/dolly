#!/usr/bin/env bash
# gpu-run.sh SCRIPT ARGS...: a node script in a GPU window on Xvfb :153, holding the GPU lock for the run.
cd /home/daug/dev/dolly/work/dh-ui
unset DISPLAY
export GPU_RUN="$(printf '%q ' "$@")"
flock /home/daug/dev/dolly/work/.slots/gpu.lock bash -c '
  Xvfb :153 -screen 0 1920x1080x24 -nolisten tcp > /dev/null 2>&1 </dev/null &
  xvfb=$!
  sleep 1
  DISPLAY=:153 systemd-run --user --scope -q -p MemoryMax=12G -p MemorySwapMax=0 nice -n 10 node $GPU_RUN </dev/null
  status=$?
  kill $xvfb
  exit $status'
