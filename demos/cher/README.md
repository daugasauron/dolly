# cher

Windows as files: aretha@0's `/dev/win` (`host/aretha`) holds each window's pixels and
events, and a window manager, an ordinary program, shows them. The managers are in Mojo, on
[aretha](../aretha) (the pixels, on the GPU or the CPU) and [tina](../tina) (Dolly's files), and only
manage windows:
- [`cher.mojo`](cher.mojo), a desktop's, with title bars (minimize, maximize, fullscreen, close),
  drag, edges the pointer takes to change a window's size, and tiles that share the screen as
  Neovim's splits do ([`tiles.mojo`](tiles.mojo), `windows tiled`), and on a phone's narrow screen a sideways swipe on the bar between workspaces ([`desk.mojo`](desk.mojo));
- [`phone-shell.mojo`](phone-shell.mojo), a phone's, one app at a time with a switcher and edge
  gestures ([`shell.mojo`](shell.mojo));
- [`solo.mojo`](solo.mojo), a screen's with one window, which the kernel scans out with no copy.

A window drawn on the GPU names its buffer, its surface (`surface HANDLE`, gpu@0's IMPORT): `cher` and
`phone-shell` import it and compose from it, `solo` presents it, and its pixels never leave the GPU
([`test/cher-gpu-browser.mjs`](test/cher-gpu-browser.mjs)).

A window opens 1 by 1 with no title. `cher` gives it the keyboard once it has said more, a title, a
size or `fill 1`, so a program that wants keys writes one of them; until then the keyboard stays where
it was, as the window may be the bar.

A window whose cursor is `captured` (SDL's relative mode: a game's aim) asks for the pointer: while
it is focused, `cher` and `solo` hold the page's pointer and give the window its moves as MOTION
records ([`test/cher-browser.mjs`](test/cher-browser.mjs)).

The phone's home screen ([`launcher.c`](launcher.c)) is a program, a window the shell is told of by
its title (`phone-shell -home launcher`). A session's script starts the manager and the programs,
with `DOLLY_WINDOWS` set. SDL2 programs open their windows there unchanged, the X server among them.
The contract is in [docs/display.md](../../docs/display.md); the design is
`tasks/20261215-135440-minimal-desktop`.

[`cherctl.c`](cherctl.c) is a program's side of cher: the `cherctl` command
([`cherctl-main.c`](cherctl-main.c)) opens a program beside another window or on a workspace of its
own, lists, shows and closes windows, and looks at one, clicks and types in it; `tabs`
([`tabs.c`](tabs.c)) is a bar with a tab a window. The programs they know are `cher-apps`'s list
([`Dollyfile-cher-apps`](Dollyfile-cher-apps)), the landing's tiles too.

## Images

- `cher-build`: `cher`, `phone-shell` and `solo` in Mojo, and `launcher`.
- `solo`: `solo` alone, for a page with one window.
- `cher`: `cher`, its bar, the terminal and [enya](../enya), which finds programs.
- `cher-cpu`: the same session drawn on the CPU's SIMD, to compare with `cher`.
- `cher-session`: `cher`'s start script and the programs it starts.
- `cher-apps`: programs on cher: how each is started, `cherctl` and a bar with tabs.
- `cher-phone`: `phone-shell` and the launcher, with the same programs as apps.

In `cher` and `cher-cpu` Ladybird waits on workspace 2 and Dear ImGui's example on 3: each is fetched and
started when its workspace is first shown (the keys file's `start`).

Test: `npm run test:demos -- cher` ([`test/`](test/)); natively, with `mojo run` and aretha and tina in the
path, [`test/cher-desk.mojo`](test/cher-desk.mojo), [`test/cher-tiles.mojo`](test/cher-tiles.mojo) and, with `text.c` linked,
[`test/cher-panel.mojo`](test/cher-panel.mojo).
