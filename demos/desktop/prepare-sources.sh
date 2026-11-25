# Sourced by scripts/prepare-image-sources.sh.
# Release archives as published; the xz and tar packages read them in Dolly.
if has_image libxft; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh libxft)" desktop/libXft-2.3.9.tar.xz
fi
if has_image icewm; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh icewm)" desktop/icewm-4.1.0.tar.gz
  copy_static demos/desktop/icewm-dolly.patch desktop/icewm-dolly.patch
fi
if has_image dmenu; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh dmenu)" desktop/dmenu-5.3.tar.gz
fi
if has_image amy-gui; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh cimgui)" desktop/cimgui-1.92.9b.tar.gz
  for source in amy-gui.zig amy-gui.h amy-gui-io.c build.zig; do
    copy_static "demos/desktop/amy-gui/${source}" "desktop/amy-gui/${source}"
  done
fi
if has_image desktop-wallpaper; then
  copy_static demos/desktop/wallpaper.c desktop/wallpaper.c
fi
if has_image fullscreen-bar; then
  copy_static demos/desktop/fullscreen-bar.c desktop/fullscreen-bar.c
fi
