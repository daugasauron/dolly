# Windows

Windows as files: the kernel's `/dev/win` (`kernel/windows.c`) holds each window's pixels and
events, and a window manager, an ordinary program, composes them on gpu@0, or into the display's
frames where the browser gives no adapter. The managers only manage windows: [`wm.c`](wm.c) is a
desktop's, with title bars, drag, minimize and close; [`phone-shell.c`](phone-shell.c) a phone's,
one app at a time with a switcher and edge gestures. The taskbar ([`taskbar.c`](taskbar.c)) and
the phone's home screen ([`launcher.c`](launcher.c)) are programs, each a window. A session's
script starts the manager and the programs, with `DOLLY_WINDOWS` set. SDL2 programs open their windows there
unchanged, the X server among them. The design is `tasks/20261210-112750-window-system`.

## Images

- `windows-build`: `wm` and `phone-shell`, and `taskbar` and `launcher`.
- `windows`: `wm` and the taskbar, with ImGui's demo, fingers, gpu-window and X.
- `windows-phone`: `phone-shell` and the launcher, with the same programs as apps.

Test: `npm run test:demos -- windows` ([`test/`](test/)).
