# Sourced by scripts/prepare-image-sources.sh. The landing's programs, for the landing-home package.
if has_image landing-home; then
  files=()
  for name in home.c href.c scroll.c scroll.h tour.html keys; do files+=("demos/landing/${name}" "/tmp/landing/${name}"); done
  for name in ui.c ui.h icon.h cherctl.c cherctl.h; do files+=("demos/cher/${name}" "/tmp/landing/${name}"); done
  # The icons amy's categories lack: drawn here, Padu's from its logo; NetSurf's, an XPM there, as a PNG.
  tar -xf "$(bash scripts/fetch-pinned-archive.sh netsurf)" -O --wildcards '*/netsurf/frontends/gtk/res/netsurf.xpm' > "${staging}/netsurf.xpm"
  node demos/landing/xpm-to-png.mjs "${staging}/netsurf.xpm" "${staging}/netsurf.png"
  for icon in demos/landing/icons/*.svg "${staging}/netsurf.png"; do files+=("${icon}" "/tmp/landing/icons/${icon##*/}"); done
  node scripts/build-source-tar.mjs "${static_dir}/landing/source.tar" "${files[@]}"
fi
