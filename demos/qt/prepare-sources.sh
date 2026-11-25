# Sourced by scripts/prepare-image-sources.sh.
# Qt's release archive as published; the xz and tar packages read it in Dolly.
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
