# Sourced by scripts/prepare-image-sources.sh. The front page's program, what it shows and its pictures, for the landing-home package.
if has_image landing-home; then
  files=()
  for name in home.c scroll.c scroll.h picture.c picture.h page.c page.h keys; do files+=("demos/landing/${name}" "/tmp/landing/${name}"); done
  for name in ui.c ui.h icon.h cherctl.c cherctl.h; do files+=("demos/cher/${name}" "/tmp/landing/${name}"); done
  node demos/landing/page-list.mjs > "${staging}/front-list"
  files+=("${staging}/front-list" /tmp/landing/list)
  for picture in $(sed -n 's/^tile [^|]*|[^|]*|\([^|]*webp\)|.*/\1/p' "${staging}/front-list" | sort -u); do
    files+=("sites/slopshare.dev/front/${picture}" "/tmp/landing/pictures/${picture}")
  done
  node scripts/build-source-tar.mjs "${static_dir}/landing/source.tar" "${files[@]}"
fi
