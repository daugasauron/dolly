# Sourced by scripts/prepare-image-sources.sh. The landing's programs, for the landing-home package.
if has_image landing-home; then
  files=()
  for name in home.c tabs.c href.c ui.c ui.h cherctl.c cherctl.h scroll.c scroll.h tour.html keys; do files+=("demos/landing/${name}" "/tmp/landing/${name}"); done
  node scripts/build-source-tar.mjs "${static_dir}/landing/source.tar" "${files[@]}"
fi
