# Pi

The Pi coding agent as npm publishes it, running under QuickJS-ng and Janis
([JavaScript](../javascript/README.md)) as an ordinary private process over
Dolly's files, processes and HTTP broker.

## Images

- `pi`: `pi`, the Pi coding agent as npm publishes it, with `ripgrep` and `fd`.
- `pi-dolly`: Pi's Dolly extension: its prompt, skill, tools, settings and theme.
- `pi-desktop`: Pi on the desktop: it sees the screen and works the pointer and keys.
- `pi-agent`: Pi coding agent with JavaScript, shell tools, ripgrep and fd.
- `pi-minimal`: Pi with a shell, POSIX tools and curl, on the fewest host modules.
- `pi-runtime`: Reusable Pi and Janis runtime.
- `pi-durable`: an agent whose work outlives its process; no code mode, SQLite, large images.
- `pi-roam`: `/roam` in Pi hands its session to tmux in this tab, not to another device.

Open `/pi-agent/`; build with `npm run image -- pi-agent`. Leave Pi with
`/exit` or Ctrl+D. In another image, `amy install pi-dolly` brings the agent
as pi-agent has it, `amy install pi` Pi alone.

## How it works

- `pi` installs `@earendil-works/pi-coding-agent` with `janis-install` from a
  copy of the registry files of the tree `package-lock.json` pins
  ([`prepare-pi-npm.mjs`](prepare-pi-npm.mjs)), so images open offline; the
  `pi` command ([`pi.c`](pi.c)) runs its `dist/cli.js`. The `pi-dolly` package
  adds the prompt, skill, settings, theme and extension, and `pi-runtime`
  installs it.
- API keys: Pi's `/login` shows a key as it is typed. `pi-key VARIABLE`
  (`pi-key OPENROUTER_API_KEY`) reads one without showing it and starts Pi with
  it in that environment variable only, as the Claude Code launcher does.
- [`dolly-tools.js`](dolly-tools.js) plugs Slop into Pi's `bash` tool and `!`,
  keeps bytes that are not UTF-8 intact in edits and adds a `download` tool and
  an `upload` tool, which runs the `upload` command (`upload@0`): the page's
  dialog takes the file the user chooses, and Pi's transcript shows why it asks.
- [`ask-user.js`](ask-user.js) adds `ask_user`, which asks the user questions in
  an HTML form, and `show_html`, which shows an HTML document such as a report;
  both run the `html` command (`html@0`), whose popup the page draws in its own
  style.
- Conversations live in `~/.pi/agent/sessions` (`/resume`); credentials in
  `~/.pi/agent/auth.json`. Images never retain them; saved sessions do.
- [`pi-durable REQUEST`](durable/pi-durable.mjs) gives the folder's agent work; after its process was
  ended by a signal, a closed tab or a crash, `pi-durable` alone goes on with what was left. `pi-durable`
  is a library: the command is ours, on its harness with Pi's models, accounts and default model.
- [pi-roam](https://github.com/w-winter/dot314) is one extension, unchanged: after `/roam [NAME]`, Ctrl+B d
  leaves the session working, and `tmux -L pi attach` comes back to it.
- [`settings.json`](settings.json) keeps Pi's regular TUI: fullscreen mode
  captures the mouse, taking selection and copy from Dolly's terminal. It
  names no model: the provider's catalog changes under any default.
- `pi --offline` skips catalog and update traffic, not model requests.

## Key files

- [`Dollyfile-pi`](Dollyfile-pi), [`prepare-pi-npm.mjs`](prepare-pi-npm.mjs), [`pi.c`](pi.c): install and launcher.
- [`SYSTEM.md`](SYSTEM.md), [`settings.json`](settings.json),
  [`skills/dolly/SKILL.md`](skills/dolly/SKILL.md): the agent's Dolly guidance.
- Tests: [`test/`](test/).

## Limits

- Pi's `pi install npm:...` needs npm, which is not here, and native addons
  do not load; `janis-install` installs npm packages.
  Dependency-free JavaScript extensions work via `~/.pi/agent/extensions/`.
- Image resizing is off: Photon needs nested WebAssembly. Another agent
  directory needs `"images": {"autoResize": false}` in its `settings.json`, or
  Pi omits prompt images it cannot resize.
- The `codemode` tool fails: its QuickJS sandbox needs nested WebAssembly and
  worker threads.
- OAuth logins depend on the provider's CORS; there is no callback listener.
- pi-durable has no code mode and sends pictures at their own size, or refuses one too large, for the
  same reason; it keeps its sessions as JSONL, since its SQLite storage needs `node:sqlite`.
- pi-roam's tmux server lives in this Dolly: no other device attaches to it, and Tailscale, which it starts
  on macOS, has no part here.
- No PTY: run `nvim` from Slop, not from Pi's shell tool.

Test: `npm run test:demos -- pi` ([`test/`](test/)).
