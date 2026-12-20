# Sourced by scripts/prepare-image-sources.sh.
if has_image tina; then
  copy_static demos/tina/tina.h tina/tina.h
  copy_static demos/tina/tina.c tina/tina.c
fi
