# Sourced by scripts/prepare-image-sources.sh.
# Release archives as published; the xz, gzip and tar packages read them in Dolly.
if has_image xcb-util; then
  while read -r pin archive; do
    copy_static "$(bash scripts/fetch-pinned-archive.sh "${pin}")" "qt/${archive}"
  done <<'ARCHIVES'
xcb_util xcb-util-0.4.1.tar.xz
xcb_util_image xcb-util-image-0.4.1.tar.xz
xcb_util_keysyms xcb-util-keysyms-0.4.1.tar.xz
xcb_util_renderutil xcb-util-renderutil-0.3.10.tar.xz
xcb_util_wm xcb-util-wm-0.4.2.tar.xz
xcb_util_cursor xcb-util-cursor-0.1.6.tar.xz
ARCHIVES
fi
if has_image libxkbcommon; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh libxkbcommon)" qt/libxkbcommon-1.9.2.tar.gz
fi
if has_image qtbase; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh qtbase)" qt/qtbase-everywhere-src-6.12.1.tar.xz
  copy_static demos/qt/qtbase-dolly.patch qt/qtbase-dolly.patch
  # Dolly's platform plugin and mkspec, which the patch adds to qtbase's build.
  node scripts/build-source-tar.mjs "${static_dir}/qt/qt-dolly.tar" \
    demos/qt/qpa-dolly /tmp/qt/qtbase-everywhere-src-6.12.1/src/plugins/platforms/dolly \
    demos/qt/mkspecs/dolly-clang /tmp/qt/qtbase-everywhere-src-6.12.1/mkspecs/dolly-clang
fi
if has_image qt-check; then
  node scripts/build-source-tar.mjs "${static_dir}/qt/qt-check.tar" demos/qt/qt-check /tmp/qt-check
fi
