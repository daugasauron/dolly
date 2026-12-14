# Sourced by scripts/prepare-image-sources.sh. The window managers' sources, for windows-build.
if has_image windows-build; then
  node scripts/build-source-tar.mjs "${static_dir}/windows/source.tar" \
    demos/windows/wm.c /tmp/windows/wm.c demos/windows/phone-shell.c /tmp/windows/phone-shell.c \
    demos/windows/compose.c /tmp/windows/compose.c demos/windows/compose.h /tmp/windows/compose.h \
    demos/windows/text.c /tmp/windows/text.c demos/windows/text.h /tmp/windows/text.h \
    demos/windows/win.h /tmp/windows/win.h demos/windows/taskbar.c /tmp/windows/taskbar.c \
    demos/windows/launcher.c /tmp/windows/launcher.c
fi
