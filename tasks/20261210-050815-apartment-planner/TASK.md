# Apartment planner: plan furniture in a 3D model of the apartment; step 1, the 3D view (3D New Era AI ported)

- STATUS: OPEN
- PRIORITY: 150
- TAGS: demo,port,rust,graphics

## State (10 December 2026)

Open: base chosen, and approved by the owner on 10 December ("I like the 3D New Era AI"). A
dedicated agent ports it, from 14:20 on 10 December. Its tree is work/newera, branch port/newera,
on round 11a's images (92d244444), and the demo goes in demos/newera/. It works until a demo is
served locally on 127.0.0.1:9079. It is an agent of its own beside the two lanes (the owner:
the new project must not take a lane from the work in progress), and round 11b does not wait for
it: before 11b starts, its tree keeps links only to the 11a images it needs.

Credit (the owner, 10 December): "I want to make sure to give credit and include links to the
main site everywhere it's used though (at least by default)". Every place Dolly uses it names 3D
New Era AI and links https://3dneweraai.com:
- the demo's README and docs/licences.md;
- the image's or package's description and the launcher entry;
- a visible line on the page that shows the editor (trusted page markup, never a guest value);
- upstream's own about box, kept.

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
