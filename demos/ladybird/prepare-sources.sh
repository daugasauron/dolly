# Sourced by scripts/prepare-image-sources.sh.
if has_image ladybird-js || has_image ladybird-deps; then
  python3 demos/ladybird/prepare-ladybird-sources.py
  for part in source vendor deps skia browser-deps; do
    copy_static "build/ladybird-source-parts/${part}.tar.gz" "ladybird/${part}.tar.gz"
  done
fi
