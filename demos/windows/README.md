# Windows

Windows as files: the kernel's `/dev/win` (`kernel/windows.c`) holds each window's pixels and
events, and a window manager, an ordinary program, composes them on gpu@0, or into the display's
frames where the browser gives no adapter. [`wm.c`](wm.c) is a desktop's, with title bars, a
taskbar, drag, minimize and close; [`phone-shell.c`](phone-shell.c) a phone's, one app at a time
with a home screen, a switcher and edge gestures. SDL2 programs open their windows there
unchanged, the X server among them. The design is `tasks/20261210-112750-window-system`.

## Images

- `windows-build`: `wm` and `phone-shell`.
- `windows`: `wm`, with ImGui's demo, fingers, gpu-window and X in its windows.
- `windows-phone`: `phone-shell` with the same programs as its apps.

Test: `npm run test:demos -- windows` ([`test/`](test/)).
