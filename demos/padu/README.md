# Padu

[Padu](https://github.com/wisnuwiry/padu), a desktop workspace for coding agents (GPL-3.0, a fork of
Waku), built from its Rust sources inside Dolly: projects, tasks, notes, the changes an agent made and
terminals in one window of `/dev/win` under `cher`, with [Pi](../pi/README.md) as the agent.

## Images

- `padu`: `padu`, a workspace for coding agents in a window, and its daemon, with Pi.
- `padu-deps`: the crates Padu depends on, compiled: the stage `padu` is built from.

`amy install padu` in a session of `cher`; `padu` or the launcher opens it. Pi needs a provider: run `pi`
in a terminal and `/login`, once.

## How it works

- `padu` draws with GPUI (bezel-gpui). [`platform`](platform/src/lib.rs) takes the place of its platform
  crate: windows, input and clipboard of `/dev/win`, drawing by whitney ([`demos/gpui`](../gpui)).
- `padu` starts `padu-daemon`, which keeps tasks in SQLite (`~/.padu`), runs `pi --mode rpc --approve` and
  the terminals, and ends with the window. They speak over a local socket, `/tmp/padu-PORT.sock`.
- [`prepare-padu-sources.py`](prepare-padu-sources.py) stages Padu and every crate its lock names for an
  offline build. [`config/padu.patch`](config/padu.patch) is what Dolly changes in Padu,
  [`config/patches`](config/patches) in the crates.

## Limits

- Pi is the agent offered; another is offered when its command is installed.
- No updates from the app, no remote daemons or tunnels, no browser panel and no MCP server: these need
  sockets of the network, or a web view. Links open through Dolly.
- New task, terminal and close are Alt+N, Alt+T and Alt+W: a browser keeps the Ctrl ones. A focused
  terminal gets every key but Alt+T, which hides it and returns to the prompt.
- Pi runs with full access to Dolly's files, as Padu starts it.
- Nothing is sent to Padu's makers. Model prices come from raw.githubusercontent.com (LiteLLM), if the
  page's network policy lets them.

## Tests

- [`padu-browser.mjs`](test/padu-browser.mjs), with a scripted model: a whole turn in the window under `cher`.
- [`padu-launch-browser.mjs`](test/padu-launch-browser.mjs): installed and opened by its entry in `amy-gui`,
  then from `enya`.
