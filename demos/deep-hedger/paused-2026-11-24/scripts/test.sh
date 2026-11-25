#!/usr/bin/env bash
# The deep hedger's browser test on a display of its own, holding the GPU lock for the run.
exec /home/daug/dev/dolly/work/dh-ui/build/dh-ui-evidence/gpu-run.sh demos/deep-hedger/test/deep-hedger-browser.mjs
