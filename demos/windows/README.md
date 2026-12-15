# Windows

Windows as files: the kernel's `/dev/win` (`kernel/windows.c`) holds each window's pixels and
events, and a window manager, an ordinary program, composes them on gpu@0, or into the display's
frames where the browser gives no adapter. The managers only manage windows: [`wm.c`](wm.c) is a
desktop's, with title bars, drag and close; [`phone-shell.c`](phone-shell.c) a phone's, one app at
a time with a switcher and edge gestures. The phone's home screen ([`launcher.c`](launcher.c)) is a
program, a window the shell is told of by its title (`phone-shell -home launcher`). A session's
script starts the manager and the programs, with `DOLLY_WINDOWS` set. The same managers in Mojo
([`wm.mojo`](wm.mojo), [`phone-shell.mojo`](phone-shell.mojo)), on [aretha](../aretha) and
[tina](../tina), are to take the C ones' place (`tasks/20261215-135440-minimal-desktop`). SDL2 programs open their windows there
unchanged, the X server among them. The design is `tasks/20261210-112750-window-system`.

## Images

- `windows-build`: `wm`, `phone-shell` and `solo` in Mojo, and `launcher`.
- `windows`: `wm` with ImGui's demo, fingers, gpu-window and X.
- `windows-phone`: `phone-shell` and the launcher, with the same programs as apps.

Test: `npm run test:demos -- windows` ([`test/`](test/)).
