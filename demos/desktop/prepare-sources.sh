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
  # The category view's icons are PNGs stb_image reads (the core stages it for Ghostty too).
  copy_static "$(bash scripts/fetch-stb.sh stb_image.h)" default/stb_image.h
fi
if has_image desktop-wallpaper; then
  copy_static demos/desktop/wallpaper.c desktop/wallpaper.c
fi
if has_image fullscreen-bar; then
  copy_static demos/desktop/fullscreen-bar.c desktop/fullscreen-bar.c
fi
if has_image amy-categories; then
  # Each application's own icon for amy-gui's category view: a PNG from its pinned source, its
  # licence in upstreams.json. The name is the package's; the path is the PNG's in the archive.
  mkdir -p "${staging}/icons"
  while read -r name pin path; do
    tar -xf "$(bash scripts/fetch-pinned-archive.sh "${pin}")" -O --wildcards "${path}" > "${staging}/icons/${name}.png"
    copy_static "${staging}/icons/${name}.png" "desktop/icons/${name}.png"
  done <<'ICONS'
ladybird ladybird */UI/Icons/ladybird.png
emacs-gtk emacs */etc/images/icons/hicolor/128x128/apps/emacs.png
mousepad mousepad */icons/128x128/org.xfce.mousepad.png
nvim neovim */runtime/nvim.png
galculator galculator */pixmaps/galculator.png
go go go/misc/chrome/gophertool/gopher.png
ICONS
fi
