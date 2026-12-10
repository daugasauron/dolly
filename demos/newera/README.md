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

## Left out on Dolly

Nothing of the editor reaches 3D New Era AI's services, or any other: the images declare no
`http@0`, and Dolly gives programs no sockets. The parts that would have tried are not compiled:

- Crash reports and usage notes (Sentry, the site's pings) and the update check: `newera-telemetry`
  takes its browser build, upstream's own, on Dolly too
  ([`prepare-newera-sources.py`](prepare-newera-sources.py) adds Dolly to each `wasm32` cfg of the
  crate), and its switches leave the menus.
- The built-in assistant's sign-in and credits, its calls to a model's provider and its keychain
  (`keyring`, `ureq`): `newera-agent` takes its browser build the same way, which has no HTTP
  transport; the assistant's panel says there is no network when asked, and a key it is given is
  kept in its file, as upstream does where there is no keychain.
- The embedded HTTP and MCP server: compiled, and not started (`--no-server`), since Dolly gives
  programs no sockets to listen on. `newera mcp --standalone` serves a project over stdio.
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
- `crates/newera`: the telemetry's tracing layer and the launch ping left out; the bridge that
  attaches `newera mcp` to an open window over loopback HTTP (`ureq`) left out, so `newera mcp`
  serves a project of its own; `newera agent` says it needs a network; `newera serve` has no
  Ctrl+C handler, which tokio's signals do not have on Emscripten (the signal's default ends it).

Crates, in [craft](../craft/README.md)'s `config/patches`: `rfd-0.18.0.patch`, Dolly's zenity
backend for the rfd 0.18 that newera locks. The rest are the craft platforms' and patches as they
are.

## Sources

[`prepare-newera-sources.py`](prepare-newera-sources.py) stages the pinned archive
([`config/sources.json`](config/sources.json)) as [craft](../craft/README.md) stages ArtCraft's
apps, with crates.io's winit, and the chair beside it.
