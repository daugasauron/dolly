# Sourced by scripts/prepare-image-sources.sh. The landing's programs, for the landing-home package.
if has_image landing-home; then
  files=()
  for name in home.c href.c scroll.c scroll.h tour.html keys; do files+=("demos/landing/${name}" "/tmp/landing/${name}"); done
  for name in ui.c ui.h cherctl.c cherctl.h; do files+=("demos/cher/${name}" "/tmp/landing/${name}"); done
  for icon in demos/landing/icons/*.svg; do files+=("${icon}" "/tmp/landing/icons/${icon##*/}"); done
  node scripts/build-source-tar.mjs "${static_dir}/landing/source.tar" "${files[@]}"
fi
