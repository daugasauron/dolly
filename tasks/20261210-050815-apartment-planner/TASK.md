# Apartment planner: plan furniture in a 3D model of the apartment; step 1, the 3D view (3D New Era AI ported)

- STATUS: OPEN
- PRIORITY: 150
- TAGS: demo,port,rust,graphics

## State (10 December 2026, 16:13)

Step 1 runs, on branch `port/newera` (tree `work/newera`, on round 11a's images at 92d244444); not
merged. Served for the owner: http://127.0.0.1:9079/ (user unit `dolly-serve-newera`,
`serve-checkout.mjs newera-editor`), whose menu starts with `newera-editor`; the editor itself is
http://127.0.0.1:9079/newera-editor/.

- **Built in Dolly** from upstream v3.12.1 (b8909f8) by Cargo, staged as craft's apps are
  (`demos/newera`): the `newera` package (its command line and editor) and `newera-editor`, which
  starts `newera gui --no-server` on the page with `~/Models/chair-damask-purplegold.glb`
  (Khronos's glTF sample, Wayfair's chair by Eric Chadwick, CC BY 4.0) to import.
- **Works** in Chrome and Firefox on gpu@0 (NVIDIA, Xvfb :151): the walls tool draws a closed
  rectangle and the rooms tool finds the room (11.04 m²); a catalog bed is placed and dragged;
  Plan › Import 3D model brings the GLB through zenity, textured in the plan and the 3D view; the
  3D view's cutaway shows room, bed and chair; Ctrl+S saves through zenity. In the shell
  `newera mcp --standalone FILE` reads the saved project and answers over stdio, the way in for
  step 2's agent. Screenshots in `work/evidence-2026-12-10/newera/`: `newera-editor-chrome.png`,
  `newera-editor-firefox.png`, `explore-chrome-*.png` and `served/` (the menu at 9079, the editor
  from it, Sign in's answer, the chair unselected in 3D).
- **Test**: `demos/newera/test/newera-gpu-browser.mjs` (listed in `run-browser-tests.mjs`' GPU
  tests), 10 of 10 alone in each browser with no step made again (`runs-5/` in the evidence). It
  checks the credit link, that no request leaves the page's origin and that WebGPU reports no
  error, and reads the saved project back through newera's MCP server and `download@0`: four
  walls that close, one room, the bed in the half it was dragged to, the chair's model and size.
  The earlier series found three faults of the test, each fixed: egui counts a click within 0.3 s
  of the one before as a double click's second (a double click on zenity's Models/ came as a
  triple click), and twice the name typed in zenity's save dialog did not take (the test waits
  0.5 s after zenity shows and checks the name it typed). `npm run test:source` passes (484).
- **Nothing leaves**: the images declare no `http@0`, and Dolly gives programs no sockets. Not
  compiled for Dolly (`target_os = "emscripten"`): Sentry, the pings and the update check
  (`newera-telemetry` and `newera-agent` take upstream's own browser builds: the staging adds Dolly
  to their `wasm32` cfgs), `keyring` and `ureq` (sign-in, credits, the assistant's calls, the
  loopback bridge of `newera mcp`). The embedded server is compiled and not started
  (`--no-server`; Dolly has no sockets to listen on). newera-cloud and newera-relay are not
  dependencies of `newera`. Sign in answers "Could not sign in: Address family not supported".
- **Patches** (each in the demo's README): `demos/newera/config/newera.patch`, 12 files, every
  change under `target_os = "emscripten"`: eframe's defaults without `links`; `keyring` and
  `ureq` out; the telemetry's callers, the update check and its switches out; the sign-in's HTTP
  call and the assistant's session end with "Dolly gives its programs no network"; `newera agent`
  says so; `newera serve` without a Ctrl+C handler (tokio has no signals on Emscripten).
  `demos/craft/config/patches/rfd-0.18.0.patch`: Dolly's zenity backend for rfd 0.18, whose web
  cfgs moved to `target_family = "wasm"` (Dolly's family too) and go back to `wasm32`. craft's
  staging takes crates.io's winit where the lock pins no fork.
- **Credit**, linking https://3dneweraai.com: the demo's README, `docs/licences.md`, both images'
  descriptions (the menu, `amy list`), and a new `credit` field of `upstreams.json` that
  `generate-routes.mjs` renders under the display of every image built from the upstream: "Built
  on 3D New Era AI: 3dneweraai.com", the route's own markup, opening a tab of its own. Upstream
  3.12.1 has no about box; its Help menu and the window's title are kept. No desktop launcher or
  amy-gui tile yet.
- **Measured**: Cargo 10 min 58 s at `-j 2` (dev profile: opt-level 1, upstream's dependencies at
  2), the `newera` image 706 s in all at a 5.9 GiB peak, `newera-editor` 16 s (820 s for
  `npm run image -- newera-editor`). Snapshots: `newera` 72.5 MB, `newera-editor` 105.7 MB. The
  editor shows 1.2 to 1.7 s (Chrome, median 1.5) and 2.2 to 2.8 s (Firefox, median 2.6) after its
  page loads (10 runs each); from the 9079 menu's link, 1.2 s and 2.0 s.
- **Limits**: settings are not kept (egui knows no data folder on Emscripten), so the editor asks
  how to connect an AI at each launch (Escape closes it) and speaks `LANG`'s language; its links
  open nothing; upstream's importer skips `KHR_texture_transform` and the sheen and specular
  extensions, and says so.
- **At merge**: the recipe pins against main (`scripts/update-recipe-pins.mjs`); this file came to
  the branch from main's bf62d7b0d, so the merge meets it as added on both sides;
  `config/domain-pages-images.txt` lists `newera-editor` (the source tests want every package
  published).

Next, step 2: the agent. `newera mcp --standalone FILE` serves a project over stdio in Dolly; how
Dolly's agent reaches the open editor (a file the editor reloads, or a local socket) is that
step's decision.

## Credit (the owner, 10 December 2026)

"I want to make sure to give credit and include links to the
main site everywhere it's used though (at least by default)". Every place Dolly uses it names 3D
New Era AI and links https://3dneweraai.com:
- the demo's README and docs/licences.md;
- the image's or package's description and the launcher entry;
- a visible line on the page that shows the editor (trusted page markup, never a guest value);
- upstream's own about box, kept.

## The owner on step 1, and step 2 (10 December 2026)

"I like it as a first draft but yeah it's a bit buggy, thats fine. In the initial dialog on launch I
want that to be connected to pi. Also go ahead and use this to create some proper demo that I can
look at, including a connected agent (through openrouter in pi) to interact with it."

Step 2, given to the dedicated agent at 16:29:
- the launch dialog connects Pi to the open editor, with one project and one undo history shared;
- Pi through OpenRouter as the personas do: http@0 rows for openrouter.ai alone, and the key never
  shown;
- a demo with the editor and Pi side by side, and a guided scenario: draw an apartment, furnish it
  at true size, check clearances, move a piece on request;
- a mocked-model browser test 10 of 10 per browser, and one live session kept as evidence;
- served on 9079.

## The owner's goal (10 December 2026)

- Plan furniture purchases and see how they fit in the apartment.
- A 3D model of the apartment, from a floor plan scan plus videos or pictures the user uploads.
- An agent to talk to, without CORS limits.
- A quick, simple 3D model of a piece of furniture from information and pictures on the web.
- Drag and drop and similar functions, so that it is user friendly.
- Models are external files that the view renders, so that a tool such as Blender can make a
  realistic one when wanted.
- It uses Dolly's tools through the Unix philosophy.
- The first step is only the 3D view.
- Not JavaScript (Dolly has no good JS runtime for it), not Java, not Blender as the editor
  (overkill); an open-source base, since making it user friendly from scratch takes long.

## Base: 3D New Era AI

https://github.com/3dneweraai/3d-new-era-ai, read 10 December:

- **License and activity:** MIT OR Apache-2.0. v3.12.1, 358 stars, 55 forks. Created
  13 September 2026, last pushed 9 December.
- **Stack:** Rust (edition 2024, rust-version 1.95; Dolly's seed has 1.98.1). The desktop
  editor is egui and wgpu through eframe (winit). PhotoCraft's port already brought winit and
  wgpu, and zenity for rfd's dialogs.
- **What it has:**
  - walls, rooms, doors and windows;
  - a scanned plan as a calibrated background, from which it finds the walls;
  - furniture at true size, from a parametric catalog;
  - OBJ, glTF and GLB import, with a file of placed pieces swappable later (the external
    models);
  - drag editing with undo;
  - layout, clash and clearance checks, and a measure tool;
  - software 3D views and path-traced photos (CPU);
  - GLB, OBJ, PDF, SVG and DXF export;
  - Sweet Home 3D import.
- **For the agent:** about 40 MCP tools (stdio `newera mcp`, or HTTP), a REST API, and plugins
  as external programs.
- **To leave out or decide in the port:**
  - Sentry crash reports and usage notes, on by default (`NEWERA_TELEMETRY=0`,
    `newera telemetry off`);
  - the built-in assistant's account and credits (`keyring`, `ureq` sign-in);
  - newera-cloud and newera-relay;
  - the embedded axum server (`newera gui --no-server` first). How Dolly's agent reaches the
    open editor (stdio MCP, or a file the editor reloads) is the next step's decision.

**Not chosen:**
- Godot with a runtime gizmo add-on: Godot runs in Dolly, but the whole planner UI would be
  ours to write.
- Cozy Nook (Bevy, AGPL) and homely-3D (Bevy, MIT): days old, no users.
- RenovaPlan (TypeScript), Sweet Home 3D (Java), the browser planners (JavaScript, three.js):
  the wrong runtime.
- FreeCAD's BIM: too large for this.

## Step 1: done when

- `newera`'s editor runs in Dolly as an image built from its upstream source, in Chrome and
  Firefox.
- In the image you can draw rooms, place and drag furniture, and import a GLB, all as files in
  Dolly's filesystem.
- Nothing is sent to its telemetry or cloud.
- A browser test covers this, 10 of 10 alone per browser.
