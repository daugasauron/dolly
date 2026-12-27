# Sourced by scripts/prepare-image-sources.sh.
if has_image dolly-window; then
  copy_static demos/dolly-window/dolly-window.h dolly-window/dolly-window.h
  copy_static demos/dolly-window/dolly-window.c dolly-window/dolly-window.c
fi
