# Sourced by scripts/prepare-image-sources.sh.
# Release archives as published; the xz and tar packages read them in Dolly.
if has_image libxft; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh libxft)" desktop/libXft-2.3.9.tar.xz
fi
if has_image icewm; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh icewm)" desktop/icewm-4.1.0.tar.gz
  copy_static demos/desktop/icewm-dolly.patch desktop/icewm-dolly.patch
fi
if has_image amy-gui; then
  copy_static demos/desktop/amy-gui.c desktop/amy-gui.c
  copy_static demos/desktop/amy-gui-icon.c desktop/amy-gui-icon.c
fi
if has_image desktop-wallpaper; then
  copy_static demos/desktop/wallpaper.c desktop/wallpaper.c
fi
