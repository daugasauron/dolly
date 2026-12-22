# Padu (agent P): findings

22 December 2026, 16:15.

## What the build needs
- 929 locked crates; 497 for Dolly's target as locked, fewer built since wgpu, naga, web-sys and the TLS
  stacks leave with bezel-gpui-platform, reqwest's `rustls` and tungstenite's `rustls`. X11, Wayland,
  portals and webviews are behind `target_os = "linux"`, which Dolly's target is not.
- The updater is compiled out by Padu's own cfgs ("Unsupported platforms keep the updater seam inert").
- Not patched away but unsupported, and says so: remote daemons and tunnels (cloudflared, ssh, tailscale),
  the MCP server and OpenCode/DeepSeek servers, which need network sockets.

## Patches (demos/padu/config)
- `padu.patch`: the daemon's loopback TCP is a local stream socket (`padu_protocol::net`; reads with a
  timeout wait in poll(), as Dolly's sockets have no SO_RCVTIMEO); SQLite uses a rollback journal, not WAL,
  since Dolly's mmap copies and WAL's index is shared by mmap; no process groups (posix_spawn refuses
  them; a process is its own group); Slop has no login mode, so no `-l` and no login-shell probe; no analytics.
- Also `padu.patch`: Pi first among the agents, Alt+N/T/W where a browser keeps Ctrl, no browser panel,
  updates, host menu or Daemon page, a project opened by its path in the command palette, the focus kept on
  a drawn element, Pi's reason for refusing a prompt in the conversation.
- crates: alacritty_terminal (no pre_exec), bezel-gpui (a Background's fields public), cc, tokio, polling
  (20261222-155100-libc-poll-rdnorm).
- Text substitution in the staging: crates that take every wasm target for a web page (async-lock,
  event-listener, bezel-*): `target_family = "wasm"` becomes `target_os = "unknown"`.

## Privacy and licences
- Padu's own servers: analytics (Umami) needs an endpoint given at build time and is not in Dolly's build;
  updates (releases.padu.dev) are compiled out. app.padu.dev is only an allowed origin of the daemon's socket.
- Other requests, each by `curl` through the page's policy: usage meters of Claude, ChatGPT and OpenCode
  where their credentials exist, and model prices from raw.githubusercontent.com (LiteLLM).
- Padu is GPL-3.0-only, its fonts OFL and MIT, file icons MIT (Material Icon Theme); crates permissive or
  MPL-2.0. What it links of Dolly's is compatible: whitney (MIT), Mojo's runtime and MAX's
  packages (Apache-2.0 WITH LLVM-exception: every .mojo file of the staged mojo-max.tar.gz says so). Their
  licence texts are not in the package; imgui-whitney and pi-gpui link the same, so one answer serves all.

## The source GPL-3.0 asks for with the binary
- Upstream: https://github.com/wisnuwiry/padu, commit fbe97a38e0a1fea8a9a386bda5f969f1f0bc6d02, its archive
  pinned by SHA-256 in demos/padu/config/sources.json.
- Dolly's changes: demos/padu/config/padu.patch, demos/padu/config/patches/*.patch, demos/padu/platform and
  demos/gpui/gpui-whitney; the staging, prepare-padu-sources.py; the build, Dollyfile-padu(-deps).
- Served beside the package, already patched: /dist/static/padu/padu.tar.gz (Padu, platform, gpui-whitney) and
  deps-00.part to deps-02.part (every crate, joined in order into one .tar.gz). Every page and npm package
  that carries `padu` must carry or name these four files: packaging takes them from the catalog's closure,
  where they are `padu-deps`'s and `padu`'s SOURCE rows. To check once the image lists have `padu`.
- The package has LICENSE, NOTICE.md and the fonts' licences in /usr/share/licenses/padu, and the lock in
  /usr/share/dolly/builds/padu.lock. docs/licences.md's GPL-3.0 row should name Padu (the coordinator's line).

## Logos in the package
Compiled into /usr/bin/padu from upstream's assets/icons, unchanged; marks of their owners, which the
GPL does not license. Upstream's NOTICE.md says nothing of them. Shown for an agent offered or in Settings:
provider-agy, -amp, -claude, -command-code, -cursor, -deepseek, -fx, -grok, -kimi, -ohmypi, -openai (Codex),
-opencode, -pi, -qoder (.svg each), and github.svg. As a file: Padu's own, padu.svg, the package's icon.

## Measured
- padu-daemon and padu-provider-test in Dolly: 465 s, 38 MB snapshot, 7.2 GB peak of Node and Chrome.
- A scripted turn (tool call, then an answer with Japanese) through Padu's Pi driver, without the window:
  passes in Chrome (18.5 s) and Firefox (26.9 s), one run each; Pi ends with the driver.
- `padu` in Dolly over `padu-deps`: about 15 min for the stage, 508 s for Padu, 7.2 GB peak; 86.3 MB snapshot.
- Under cher in Chrome, CPU path, one run: first frames 1.9 s after the command; a key to the screen's next
  frame 16 ms (median of 22 typed), 42-97 ms for the palette; Padu 291 MB and its daemon 283 MB in
  /proc/memory, most of it an arena reserved (the same task). 25 Workers more with cher, Padu and the daemon.
- Natively over the real whitney (CPU): 86 MB resident, 46 threads.

- Padu's own tests, natively with the patch: 1,151 pass, 2 fail: the settings list without the Browser and
  Daemon pages (hidden here on purpose), and one that needs a newer Git than this machine's.

## For the coordinator to add
- Not in amy-categories: the X desktop shares that file and has no cher; the launch test adds a line of its own.
- config/npm-images.txt and config/domain-pages-images.txt: `padu`; the
  landing's tile: `padu`. `padu-deps` is a build stage and ships nowhere.
- demos/run-browser-tests.mjs: `padu/test/padu-browser.mjs`, with a GPU window, as cher's; `padu/test/padu-launch-browser.mjs`
  needs none.
- The tile's icon is upstream's, /usr/share/icons/hicolor/scalable/apps/padu.svg in the package.
