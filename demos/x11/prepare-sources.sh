# Sourced by scripts/prepare-image-sources.sh.
# X.Org's release archives as published: gzip, and the xz and tar packages,
# read them inside Dolly. (pin, archive name)
stage_x11() {
  while read -r pin archive; do
    copy_static "$(bash scripts/fetch-pinned-archive.sh "${pin}")" "x11/${archive}"
  done
}
if has_image x11-libs; then
  stage_x11 <<'ARCHIVES'
xorgproto xorgproto-2026.1.tar.gz
xtrans xtrans-1.6.0.tar.gz
xcb_proto xcb-proto-1.17.0.tar.gz
libxau libXau-1.0.12.tar.gz
libxcb libxcb-1.17.0.tar.gz
libx11 libX11-1.8.14.tar.gz
libxext libXext-1.3.7.tar.gz
libxrender libXrender-0.9.13.tar.gz
libxfixes libXfixes-6.0.2.tar.gz
libxi libXi-1.8.4.tar.gz
libice libICE-1.1.2.tar.gz
libsm libSM-1.2.6.tar.gz
libxt libXt-1.3.1.tar.gz
libxmu libXmu-1.3.1.tar.gz
libxpm libXpm-3.5.20.tar.gz
libxaw libXaw-1.0.16.tar.gz
libxrandr libXrandr-1.5.5.tar.xz
libxcursor libXcursor-1.2.3.tar.xz
libxdamage libXdamage-1.1.7.tar.xz
libxcomposite libXcomposite-0.4.7.tar.xz
libxinerama libXinerama-1.1.6.tar.xz
ARCHIVES
fi
while read -r program pin archive; do
  if has_image "${program}"; then
    copy_static "$(bash scripts/fetch-pinned-archive.sh "${pin}")" "x11/${archive}"
  fi
done <<'ARCHIVES'
pixman pixman pixman-0.46.4.tar.gz
libxkbfile libxkbfile libxkbfile-1.2.0.tar.xz
xkbcomp xkbcomp xkbcomp-1.5.0.tar.gz
xkeyboard-config xkeyboard_config xkeyboard-config-2.48.tar.xz
libmd libmd libmd-1.3.0.tar.xz
libxfont2 libxfont2 libXfont2-2.0.10.tar.gz
ARCHIVES
if has_image xorg-server; then
  stage_x11 <<'ARCHIVES'
xorg_server xorg-server-21.1.26.tar.gz
ARCHIVES
  # Xsdl, which the patches add to the server's build, and Dolly's patch.
  node scripts/build-source-tar.mjs "${static_dir}/x11/xsdl.tar" \
    demos/x11/xorg-server-xsdl.patch /tmp/xorg/xorg-server-xsdl.patch \
    demos/x11/xorg-server-dolly.patch /tmp/xorg/xorg-server-dolly.patch \
    demos/x11/xsdl/sdl.c /tmp/xorg/xorg-server-21.1.26/hw/kdrive/sdl/sdl.c \
    demos/x11/xsdl/meson.build /tmp/xorg/xorg-server-21.1.26/hw/kdrive/sdl/meson.build
fi
while read -r program archive; do
  if has_image "${program}"; then
    copy_static "$(bash scripts/fetch-pinned-archive.sh "${program}")" "x11/${archive}"
  fi
done <<'ARCHIVES'
twm twm-1.0.13.1.tar.gz
xclock xclock-1.2.1.tar.gz
xeyes xeyes-1.3.1.tar.gz
ARCHIVES
if has_image xdotool; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh xdotool)" x11/xdotool-4.20260303.1.tar.gz
  copy_static "$(bash scripts/fetch-pinned-archive.sh libxtst)" x11/libXtst-1.2.6.tar.xz
  copy_static demos/x11/x-focus.c x11/x-focus.c
fi
if has_image xterm; then
  # The release as GitHub archives it, and xterm-pty.c, Dolly's part.
  copy_static "$(bash scripts/fetch-pinned-archive.sh xterm)" x11/xterm-414.tar.gz
  copy_static demos/x11/xterm-pty.c x11/xterm-pty.c
fi
if has_image x11-clipboard; then
  copy_static demos/x11/x11-clipboard.c x11/x11-clipboard.c
fi
if has_image x11-window; then
  copy_static demos/x11/x11-window/x11-window.c x11/x11-window.c
  copy_static demos/x11/x11-window/x11-window.h x11/x11-window.h
fi
# What Qt's xcb platform links beyond x11-libs: the xcb-util libraries and libxkbcommon.
if has_image xcb-util; then
  stage_x11 <<'ARCHIVES'
xcb_util xcb-util-0.4.1.tar.xz
xcb_util_image xcb-util-image-0.4.1.tar.xz
xcb_util_keysyms xcb-util-keysyms-0.4.1.tar.xz
xcb_util_renderutil xcb-util-renderutil-0.3.10.tar.xz
xcb_util_wm xcb-util-wm-0.4.2.tar.xz
xcb_util_cursor xcb-util-cursor-0.1.6.tar.xz
ARCHIVES
fi
if has_image libxkbcommon; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh libxkbcommon)" x11/libxkbcommon-1.9.2.tar.gz
fi
