# 3D New Era AI

[3D New Era AI](https://3dneweraai.com) 3.12.1
([source](https://github.com/3dneweraai/3d-new-era-ai), MIT OR Apache-2.0), a home design
editor in Rust, built inside Dolly by Cargo from its pinned sources, offline, as the `newera`
package. It has walls, rooms, doors and windows, furniture from its catalog at true size, and OBJ,
glTF and GLB models, in a floor plan and a 3D view. Its window is egui's on wgpu and winit, which
run on the platforms Dolly gives ArtCraft's apps ([craft](../craft/README.md)), and its file
dialogs are the `zenity` package's
([task](../../tasks/20261210-050815-apartment-planner/TASK.md)).

The page that shows the editor credits 3D New Era AI under it, with a link to 3dneweraai.com:
the page's own markup, from the `credit` of its entry in [`upstreams.json`](upstreams.json)
(`scripts/upstreams.mjs`), which every image built from it shows.

## Images

- `newera`: 3D New Era AI's home design editor, newera (3dneweraai.com)
- `newera-editor`: 3D New Era AI's editor on the page, with a chair to import
- `newera-pi`: 3D New Era AI's editor beside Pi, which works on the open project

`newera-editor` starts `newera gui --no-server`, in English as Dolly's `LANG` asks, with an
empty project; quitting it leaves a shell where the same command opens it again, `upload` brings
a plan or a model from the computer and `download` sends a file back. Its `~/Models` holds
Wayfair's Damask chair (CC BY 4.0, by Eric Chadwick) from Khronos's glTF sample assets, to import.

In Chrome and Firefox on an NVIDIA GPU (2026-12-10) the page shows the editor 1.2 to 1.7 s
(Chrome) and 2.2 to 2.8 s (Firefox) after the image's page loads. Its walls tool draws a room's walls and its rooms tool finds the room;
a piece of the catalog placed in it is dragged elsewhere; Plan › Import 3D model brings
`~/Models`' chair through zenity's dialog, and the 3D view's cutaway shows both; Ctrl+S saves
the project through zenity. In the shell, `newera mcp --standalone` reads the saved project and
answers over stdio: four walls, a room, the bed where it was dragged, the chair's model
([test](test/newera-gpu-browser.mjs), 10 of 10 alone in each browser). Cargo compiles the
package in 11 minutes in the image build (`-j 2`), at 5.9 GiB; the package's snapshot is 72 MB,
`newera-editor`'s 106 MB.

Not kept between launches: settings, which eframe keeps where egui knows a data folder, and it
knows none on Emscripten. So the editor speaks the language `LANG` names, and asks at each launch
how to connect an AI to it (Escape closes that). Its links (Help, the connection dialog) open
nothing, as Dolly gives programs no browser, and the assistant's Sign in says it could not sign
in. Upstream's importer does not read
`KHR_texture_transform` and the sheen and specular extensions the chair uses, and says so; the
chair imports with its textures.

## Pi beside the editor

`newera-pi` is an X desktop of the page: the editor on the right and Pi on the left, whose
[`newera.js`](pi/newera.js) extension gives Pi the editor's own MCP tools. The editor serves them
on a local socket, `/tmp/newera.sock` (Dolly gives programs no network to serve HTTP on, and local
sockets between its processes), and `newera mcp` relays its stdio there, as it attaches to an open
window's HTTP server elsewhere. So Pi's changes are made in the open project, the person sees each
as it is made, and they are steps of the editor's one undo history, which Ctrl+Z in the editor
walks back. The editor's Connect your AI dialog names Pi first and shows it connected, with its
calls; its Connect runs `newera-pi`, which opens Pi's terminal or raises it, and so does the
editor's AI assistant button there.

The desktop has `amy` (the site's packages), `nena` (the host modules) and FFmpeg. Pi's
walkthrough skill turns a video of a home into a first plan: the person uploads it when Pi asks,
`ffmpeg` cuts its frames, Pi's read tool sends them to the model as images, and Pi draws what it
sees with the editor's tools, saying which sizes are guesses and which measurements would settle
them. With a 62 s phone walkthrough of a home (10 December 2026, Chrome) Pi asked for the video,
cut six contact sheets of its frames, read them and drew ten rooms and about 25 pieces in four
minutes, 21 requests for 0.51 dollars: a coherent first plan whose sizes wait for a tape measure. The toolbar's Terminal opens a shell: `upload` brings a file into it, such as a `.newera`
project to open with the editor's File › Open (in `~/plans`).

Pi asks for an OpenRouter key at a prompt that does not show it; the key stays in the tab and goes
to openrouter.ai alone, the one request the image's `HTTP` row admits. The model is Anthropic's
Claude Sonnet 5.5 through OpenRouter (2 dollars a million tokens in, 10 out, on 10 December 2026).

To try first: give Pi the key, close the Connect your AI dialog (it shows Pi connected), and ask
"Draw a small apartment, 8 by 6 m: a living room with an open kitchen along the south half, and
along the north a bedroom and a bathroom, with a front door, doors into both rooms and windows";
then "Furnish the bedroom from the catalog at true sizes: a double bed, two nightstands, a
wardrobe, and a small desk with a chair, and check the clearances"; drag the bed in the plan, and
ask Pi to fix what that broke. Ctrl+Z in the editor undoes Pi's steps too. Pi checks its work with
the editor's layout and ergonomics checks and shows the plan it rendered in its terminal.

In a session of these steps (10 December 2026, Chrome) Pi drew the walls, rooms, doors and
windows in one step each, furnished the bedroom and found the bed's foot 27 cm from the wall (a
208 cm bed in a 235 cm room); when the bed was dragged into the door's swing it moved it partway
back and the nightstands with it, and said why; then it furnished the kitchen and the living room:
19 requests, 34 tool calls, 0.40 dollars. Pi's key prompt shows 3.4 to 5.9 s after the page loads
in Chrome and 8 to 26 s in Firefox ([test](test/newera-pi-browser.mjs), 10 of 10 alone in each
browser, the model mocked: the page relays openrouter.ai to the test's server, and one tool call
makes a room that Ctrl+Z in the editor takes back; then ffmpeg's test pattern, made in the session,
comes back through the page's download and upload, and its first frame goes to the model as an
image).

## Left out on Dolly

Nothing of the editor reaches 3D New Era AI's services, or any other: `newera` and
`newera-editor` declare no `http@0`, `newera-pi`'s one `HTTP` row is Pi's model at OpenRouter, and
Dolly gives programs no network sockets. The parts that would have tried are not compiled:

- Crash reports and usage notes (Sentry, the site's pings) and the update check: `newera-telemetry`
  takes its browser build, upstream's own, on Dolly too
  ([`prepare-newera-sources.py`](prepare-newera-sources.py) adds Dolly to each `wasm32` cfg of the
  crate), and its switches leave the menus.
- The built-in assistant's sign-in and credits, its calls to a model's provider and its keychain
  (`keyring`, `ureq`): `newera-agent` takes its browser build the same way, which has no HTTP
  transport; the assistant's panel says there is no network when asked, and a key it is given is
  kept in its file, as upstream does where there is no keychain.
- The embedded HTTP server: compiled, and not started, since Dolly gives programs no network
  sockets to listen on; the window serves MCP on a local socket instead (above). `newera-editor`
  starts the editor without it (`--no-server`).
- newera-cloud and newera-relay are crates of the workspace that `newera` does not depend on.

## Patches

[`config/newera.patch`](config/newera.patch), each change under `target_os = "emscripten"`, the
target Dolly's Rust is, so upstream's other builds stay as they are:

- `Cargo.toml`, `crates/newera-app/Cargo.toml`: eframe without its `links` feature, whose
  `webbrowser` crate would call the page's JavaScript to open a link (WordCraft's reason); without
  `keyring` and `ureq`.
- `crates/newera-app`: the calls to the telemetry's analytics and update check, and its switches,
  left out; the keychain left out of the key's storage; the sign-in's and the credits' one HTTP call,
  and the assistant's session, end with "Dolly gives its programs no network".
- `crates/newera`: the telemetry's tracing layer and the launch ping left out; the window serves
  MCP on a local socket, noting each client's greeting and calls for the Connect your AI dialog as
  the HTTP server notes them, and `newera mcp` relays its stdio to that socket in place of the
  bridge over loopback HTTP (`ureq`) (`src/dolly.rs`); `newera agent` says it needs a network;
  `newera serve` has no Ctrl+C handler, which tokio's signals do not have on Emscripten (the
  signal's default ends it).
- `crates/newera-mcp`: `serve_connection`, the stdio server over any connection.
- `crates/newera-app`: the Connect your AI dialog names Pi first (`newera-pi`), and the built-in
  assistant's panel starts closed, as Pi is the agent here; where `newera-pi` is installed, the AI
  assistant button raises Pi instead of the panel.

Crates, in [craft](../craft/README.md)'s `config/patches`: `rfd-0.18.0.patch`, Dolly's zenity
backend for the rfd 0.18 that newera locks. The rest are the craft platforms' and patches as they
are.

## Sources

[`prepare-newera-sources.py`](prepare-newera-sources.py) stages the pinned archive
([`config/sources.json`](config/sources.json)) as [craft](../craft/README.md) stages ArtCraft's
apps, with crates.io's winit, and the chair beside it.
