# Apartment planner: plan furniture in a 3D model of the apartment; step 1, the 3D view (3D New Era AI ported)

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: demo,port,rust,graphics

## State (10 December 2026, 21:15)

Steps 1 and 2 are merged (7fb831a0f, 537b69352). Step 3, from the owner (20:00): "it doesnt have
nena/amy", "I uploaded a video I want ot to convert it into a design", "The thing thats missing now
is ffmpeg". On branch `port/newera` (tree `work/newera`), not merged. Served:
http://127.0.0.1:9079/newera-pi/ (user unit `dolly-serve-newera`).

- **The owner's video**: reconstructed into a first design, privately: everything of it (frames,
  the layout, the project file, renders) stays in `work/apartment-private/`, never in git, an
  image or a site. Frames went to OpenRouter alone after the owner allowed it (Gemini, for a
  second reading of the walk; `sent.log` there records what, which model and the cost). The
  design was drawn with the editor's own tools in Dolly (`newera mcp` in the open editor of
  newera-pi, one call after another), and drawn again from three photos the owner took from the
  study (v2, 21:13). To open it: the desktop's Terminal (it opens in ~/plans), `upload
  apartment.newera`, then the editor's File › Open (or ask Pi to open `~/plans/apartment.newera`).
- **newera-pi** now has amy, nena and FFmpeg (INSTALL rows, `packages@0` and `nena@0`; its images
  only), and Pi's walkthrough skill: a video uploaded when Pi asks, its frames by `ffmpeg`, read as
  images by the model (Pi 1.8.0's read tool sends them; Sonnet 5.5 takes images), the plan drawn
  with the editor's tools. The editor's AI assistant button raises Pi there (the built-in assistant
  cannot reach a model on Dolly). The test adds the video's way: ffmpeg's test pattern made in the
  session, downloaded and uploaded back through the page, its frames cut by ffmpeg, one read by
  Pi's read tool and sent to the mocked model as an image: 10 of 10 alone in each browser
  (`runs-pi-4/`; Pi's prompt 3.8 to 5.8 s in Chrome, 9 to 23 s in Firefox). `runs-pi-3/` found a
  race, fixed: the upload's dialog is modal, so the test's model asks for the upload only once the
  person has saved the video.
- **amy on 9079**: the tree links the 183 packages whose snapshots night-1201 holds at this tree's
  inputs (`work/newera-link-catalog.py`) and builds amy's own; registered with every complete image
  (260). Not in it: contourpy, pillow, openimageio (pinned differently there) and the images whose
  static sources round 11b changed (godot, llama, donna, mojo, amy-gui). The links are hardlinks:
  unlink them before night-1201's next round replaces its snapshots (up to 18 GB kept alive).
- **Pi from a video, live** (Chrome, 20:29 to 20:33, the owner's video, allowed to OpenRouter):
  Pi took the walkthrough skill, asked for the video with its upload tool (16 MB through the
  page), made six contact sheets with ffmpeg, read them, and drew 10 rooms and about 25 pieces in
  the open editor; it named its guesses and the measurements that would settle them, then saved
  and offered the project and a plan render: 21 requests, 51 tool calls, 0.51 dollars. Its plan is
  a coherent guess, not the walk's order of rooms; the private reconstruction follows the walk.
- **"Super buggy"**, what the owner meets first, by priority. Fixed here: no nena or amy, no
  ffmpeg; the AI assistant button opened the built-in assistant's sign-in, which cannot work on
  Dolly (it raises Pi now); file dialogs opened in /workspace (the editor runs in ~/plans). Open:
  1. Keys typed into the X desktop are lost right after a click that moves the focus to a
     window, and while Ghostty starts (the live session's first request began "raw a small
     apartment"). Not newera's: the desktop's input path (Xsdl, IceWM focus); to investigate.
  2. The Connect your AI dialog covers the editor at each start (Escape closes it), and its
     Close button moves down as calls are listed.
  3. A page load is a new session: the key is asked again, and a project not downloaded is gone
     (Pi's download tool, or `download` in the Terminal, keeps one).
  4. The plan shares the window with the 3D view, and Pi's drawing is not framed: the hand tool
     pans the plan, the wheel zooms it (File › Open frames it).
  5. Firefox shows Pi's prompt 8 to 26 s after the page, Chrome 3 to 6 s.
  6. Upstream's: a new project saves as "Nova casa.newera"; the catalog's names reach Pi in
     Portuguese; Help's links open nothing; the glTF importer skips three extensions.

- **The bridge**: the editor serves its own MCP tools (66) on a local socket, `/tmp/newera.sock`,
  as it serves them over HTTP elsewhere (Dolly gives programs local sockets, no network to listen
  on), and `newera mcp` relays its stdio there (`src/dolly.rs` of the patch). Pi's extension
  `demos/newera/pi/newera.js` starts `newera mcp` and registers each tool as Pi's. One project, one
  undo history: Pi's changes are the open window's, shown as they are made. The Connect your AI
  dialog names Pi first, shows it connected with its calls, and its Connect runs `newera-pi`.
- **The demo** `newera-pi`: an X desktop (Xsdl, IceWM) with Pi's Ghostty on the left and the
  editor on the right, both opened at start; the toolbar and Ctrl+Alt+A / Ctrl+Alt+E bring either
  back. Pi through OpenRouter as the personas do: `HTTP POST` to openrouter.ai's chat completions
  alone, the key at `secretenv`'s hidden prompt, kept in the tab. Model: `anthropic/claude-sonnet-5.5`,
  2 dollars a million tokens in, 10 out (10 December 2026).
- **Live session** (Chrome, 17:44 to 17:51): Pi drew the 8 by 6 m apartment (walls, three rooms,
  three doors, windows), rendered the plan and showed it in its terminal; furnished the bedroom
  at catalog sizes and reported its clearances (the bed's foot 27 cm from the wall, which a 208 cm
  bed in a 235 cm room cannot avoid); after the bed was dragged by hand into the door's swing, it
  moved it partway back with the nightstands and the chair, and said why; then the kitchen, a sofa,
  a TV and a dining table, with the path from the front door checked. 19 requests, 34 tool calls,
  no key in any request body (each was checked for the key's prefix). Spend 0.40 dollars by
  OpenRouter's usage of the key (0.140 to 0.543 dollars over the session; Pi counted 0.47). Transcript and screenshots in
  `work/evidence-2026-12-10/newera/live-1/` (`transcript.txt`, `out/*.png`).
- **Test**: `demos/newera/test/newera-pi-browser.mjs` (in `run-browser-tests.mjs`' GPU list), the
  model mocked: the page relays openrouter.ai to the test's server (`data-http-relays`), whose model
  calls `create` for a room; the test checks the room's ids in the tool's answer, the person's words
  arriving whole, Pi's tools and system prompt, the key only in the Authorization header, Ctrl+Z in
  the editor taking the room back (Pi's `home` then counts no walls), no request leaving the page's
  origin, the credit link. 10 of 10 alone in each browser, none typed again (`runs-pi-2/` in the
  evidence; `runs-pi-1/` stopped after three passes when I rebuilt `newera-editor` under it, which
  registered that image's closure alone). Pi's key prompt shows 3.4 to 5.9 s after the page loads
  in Chrome, 8 to 26 s in Firefox. Served: from the 9079 menu, 3.7 s (Chrome) and 19.3 s (Firefox),
  the credit's link and no request leaving the origin (`served/pi-*`).
- **Found on the way**: Playwright's `keyboard.type` sends capitals without Shift, which the X
  server reads unshifted: the tests press Shift themselves. IceWM moves a window after its first
  `xdotool windowmove`, so `newera-window` moves it again after 3 s, as the office persona does.
  `newera mcp` answers a file of requests concurrently (rmcp spawns each), so a script of calls
  goes one at a time, each after the last one's answer (as Pi's extension does).
- **Core**: none touched in steps 2 and 3 (`scripts/core-impact.sh`: its images). Step 3 rebuilt
  newera (Cargo, 25 min on a loaded machine), newera-editor and newera-pi. `npm run test:source`
  passes (484).
- **Step 1's image** `newera-editor`: its assistant panel starts closed, so the plan is wider and
  step 1's test follows it: 10 of 10 alone in each browser on the rebuilt image (`runs-7/`).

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

## Closed 10 December 2026: parked, not done

The owner, about 22:00: "I'm kind of done with this. I don't like the newera app. Too many buttons
and stuff. ... Park the thing and start on this new project in a dedicated subagent."
- What was done stays in main:
  - the editor built in Dolly (7fb831a0f);
  - Pi connected through OpenRouter (537b69352);
  - amy, nena, ffmpeg and the walkthrough skill (765be632d);
  - the open HTTP policy and the model fixes (on port/newera, merged if its series passed).
- The owner's apartment reconstruction (v1 to v3) stays in work/apartment-private/ (private).
- The goal continues in tasks/20261210-130036-home-planner: one fullscreen app, the agent on the
  left, the plan over 3D, drawing on both.
