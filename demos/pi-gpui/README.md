# Pi GPUI

[Pi GPUI](https://github.com/bytesbay/pi-gpui), a native window for the [Pi](../pi/README.md) coding
agent, built inside Dolly by Cargo on GPUI's platform for whitney ([`demos/gpui`](../gpui/README.md)):
a window of `/dev/win` under `cher`, with no X, Wayland or WebGPU library in the program.

## Images

- `pi-gpui`: Pi GPUI, a window for the Pi coding agent, with Pi and Git.
- `pi-gpui-crates`: a build stage: every crate it needs, compiled, its tree kept.

`amy install pi-gpui` in a session of `cher`; `pi-gpui [FOLDER]` or the launcher opens it.

## How it works

- It runs the installed `pi --mode rpc` over pipes, one for each open session, and shares its
  accounts, models, extensions and sessions.
- [`prepare-pi-gpui-sources.py`](prepare-pi-gpui-sources.py) stages upstream's archive, every crate
  its lock names and gpui 0.2.2 with its whitney platform, for an offline build.
- [`config/pi-gpui.patch`](config/pi-gpui.patch) is what Dolly changes in the app; each change says why.
- `~/.config/pi-gpui/welcome.json`, `{"text": "...", "examples": ["...", "..."]}`, is what an empty
  session shows in place of upstream's words: a click puts an example in the message field.
- Which project and session are shown is in `~/.config/pi-gpui/state.json`, written as it changes, so
  a restored session of Dolly opens the conversation it was saved in.
- [`settings.json`](settings.json) and [`theme.json`](theme.json) are the defaults the package
  installs: Dolly's colours and Iosevka.

## Limits

- No updates from the app: it is no bundle its updater knows, and `amy` brings Pi and its extensions.
- Dolly has no trash and no file manager: deleting a session and showing a file in one say so.
