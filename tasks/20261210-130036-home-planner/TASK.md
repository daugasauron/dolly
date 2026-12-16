# Home planner: a one-screen app, agent on the left, floor plan over 3D on the right, draw on both to show the agent, drag and raise things

- STATUS: OPEN
- PRIORITY: 200
- TAGS: demo,design,gpu,agents

## State (16 December 2026, 20:15): version 1.2 served

Version 1.2 (feature/home-planner-next; the eraser takes what it sweeps between events, four of
IKEA's models carried by the package, the draco package) passed its series: the browser test 10 of
10 in Chromium (356 to 417 s, peak 3.7 GB) and 10 of 10 in Firefox (326 to 351 s, peak 4.2 GB), no
boot runaway (work/home-planner-test build/hp-v12x); draco's package test 10 of 10, both browsers
(build/draco-x). draco's case first failed: the image's grep is a text tool and stops a line at its
first NUL, so it never saw the .glb's JSON; the case reads it through strings (a1aff2f5c). Swapped
into 9081 at 20:10 (build/hp-swap.sh); /home/ booted in 24 s, /demo/ in 12 s. It goes into the core
round of 16 December.

## Earlier state (15 December 2026, 23:30): version 1

The owner accepted feature/home-planner 7a9a98243 as version 1, the one to merge (15 December): the
app and its packages, the example plan, no one's home. Its 10-run series per browser made the test's
notch check fail four times, each time a guess from pixels (below); version 1 is now 16b1a2f2a:
the app as accepted plus `plan pick`, which the check asks. On it the mocked browser test passed 10
of 10 alone in each browser (15 December, 19:52 to 23:30, paused for round 11p's tests between
Firefox's 6th and 7th; work/home-planner-test build/hp-v1e-f, hp-v1e-f2, hp-v1e-c): Firefox 306 to
336 s, peak 4.2 GB; Chromium 315 to 326 s, peak 3.7 GB. Ready for a round.

The series, 15 December (work/home-planner-test, build/hp-v1*):
- Chromium 1 to 5 passed on 7a9a98243's test; run 7 (hp-v1-loop-c run 2) lost its browser at
  17:33 while it typed to Pi: no assertion, no OOM record. The machine's load reached 218 then
  (lane A's builds over round 11p), and the video agent's Chrome GPU process died the same minutes:
  the environment, not the app (the coordinator's verdict).
- Firefox run 1 (18:14) was killed at boot by its scope's 12 GB cap: Firefox's parent process at
  10.6 GB, as once at 12:37; lane A found the cause in gpu@0 (task
  firefox-render-memory-runaway).
- The notch check (a click where a corner was cut off the box chooses nothing) failed four times:
  the middle of the pixels the cut changed fell on the box's new faces; the box stood half through
  the east wall, so the corner cut was behind it; a shaded face failed the colour test; the camera
  was still easing between the pictures. It now asks the app (`plan pick X,Y,H`: where a point of
  the plan shows in 3D and what a click there chooses) at the cut corner's middle, from the plan's
  notch: nothing; and at the rest of the box: the box. 16b1a2f2a.

What version 1 does:
- One window: Pi on the left, in its own terminal (`/login`, `/model`, Escape stops a turn); the
  plan from above over the same plan in 3D on the right; on a phone's upright screen the agent
  under them. Everything said to Pi goes with a picture of both views, the pen's marks on them.
- Plan and 3D: drag furniture, doors and windows, walls and corners; pieces settle flush against
  walls; the wheel turns a held piece; a pen in three colours, an eraser, Clear all; Ctrl+Z or
  `undo`. 3D by mouse, keys (W A S D, Q and E for the eye's height) and touch; pieces picked by
  their surfaces; doors opened by a click, sliding ones leaf by leaf; walls between the eye and
  what it looks at cut low, and what is in or on them with them; an eye standing in a room stays
  in front of its walls.
- Pieces: 20 of Poly Haven's models (CC0, pinned), generic shapes, and pieces Blender makes to
  measure (kitchens, wardrobes and cabinets, beds, sofas, tables, lamps, curtains, a bathroom's);
  a shop's 3D file uploaded through Files into the person's own items; things made from photos
  and dimensions. Tiles: Poly Haven's textures, drawn tiles, paints, a photo of a surface; on
  floors, walls, bands of walls and ceilings.
- Render: Blender's Cycles, 64 samples (draft 32, final 128), from the 3D view's camera or at eye
  level from a point the agent names; daylight or evening by the lamps; a busy line with Cancel.
- The agent's tools are commands on the plan's file: `plan` (list, set, add, rm, shot, render,
  and checks: a room's outline with no wall, a curtain through a piece) and `models`.

Known not to, in version 1:
- The plan lives in the tab: a reload starts from the example. Files saves it.
- Renders are slow: about two minutes in Dolly at 64 samples, several times that on a loaded
  machine. This Blender has no denoiser (OpenImageDenoise needs ISPC, which has no WebAssembly
  target); a compositor blur takes the grain away.
- Through the windows only a plain sky and ground: nothing of a home's surroundings. A start on
  them (boxes in textures round the house) is kept, not to be merged, on
  notes/home-planner-surroundings.
- Claude through OpenRouter answers only as Sonnet 5.5 and Opus 5.5 (task
  pi-openrouter-claude-cors); other models through OpenRouter answer.
- One floor of one home; wall heights are the agent's to change; USDZ files cannot be read.
- Firefox ran away to 36 GB once during a render (task firefox-render-memory-runaway, not seen
  again); the test caps each browser it starts at 12 GB.

The worktrees: feature/home-planner is checked out in work/home-planner, which serves; builds and
tests happen in work/home-planner-test (feature/home-planner-next), fast-forwarded into it.

## The 3D view froze while Blender rendered (found 16 December)

The video agent saw the app freeze during a render (15 December). The page showed no new frame from
Cycles' start until Blender quit: 40 to 48 s of a 64-sample render, longer with `-t 1`. Godot did not
stop. Its presents went on at about 60 a second, but the page hid them.

The cause is Blender's port (demos/blender/webgpu/wgpu_backend.cc), not the core. Its first GPU
context opens the gpu@0 scope, and an offscreen one opened it with a 64 by 64 surface. A background
render takes such a context: the compositor's device is the GPU in a factory startup, and Blender
enables the context before the engine runs. The kernel admits a descendant's surface over its
parent's (host/gpu/kernel.c), and Blender descends from the app. So the page showed Blender's empty
surface over Godot's until Blender closed it.

The measurements, on :153 with a debug log in the GPU Worker (not committed):
- Godot's scope opens 64 by 64 at boot. Blender's scope opens 0 by 0 (its probe), then 64 by 64
  12 s into the command, and the surfaces become [Godot, Blender].
- Godot's presents then counted hidden, 53 to 60 a second, until Blender closed at the end.
- With the Worker taking Blender's 64 by 64 as no surface, the same render left at most 1 s without
  a frame: Cycles 39.8 s, the picture written.
- Bisecting render.py ruled out the scene's parts: each stage cut before `bpy.ops.render.render`
  left the frames at 28 to 46 a second.

The Chrome trace across the stall is a cut of the page's, the GPU Worker's and Godot's threads:
work/home-planner-test/build/freeze-1-stall.json.gz. In it CrGpuMain's WebGPU calls drop from about
2,000 to about 540 a second, while the Worker keeps 120 animation frames a second.

The fix, in v1.1 (d580b829d): an offscreen context opens the scope without a surface. With it
the test's draft render went at most 0.4 s (Chromium) and 0.6 s (Firefox) without a frame
(16 December, 05:00 to 05:12, build/hp-v11-c and hp-v11-f). A window's context is still the
first in an interface session, so its surface keeps the window's size. The test now asserts that
frames reach the page all through the draft render (at most 5 s without one).

## The owner (10 December 2026, about 22:00)

"I'm kind of done with this. I don't like the [earlier] app. Too many buttons and stuff. I don't want
people to have to learn how to use the app. I want it to be more like "iphone" - one button. I like
the top/bottom view of floorplan and 3d view, and the agent on the left. The main thing I want is to
be able to draw, on both the floor plan and the 3d area. I like to be able to drag things around,
raise/lower walls, generic windows/doors and furtinuter, but theres just too many buttons. I want it
to be more modular and free. Like right now I see that the layout is wrong, I want to be able to
draw on the floor plan to show whats wrong and then the agent can read that as input through the
screenshot. Also, I'm not sure all fo X11 is really needed, but maybe keep it for now, but I want
the new app to be fullscreen instead of a pi windows and an app window. Park the thing and start on
this new project in a dedicated subagent. It can take the video/pictures I've sent as input. Work on
this overnight."

Then: "Also I want the 3d part to be controllable by like wasd and mouse scroll etc to move around
smoothly."

## What it is

- **One fullscreen app,** straight to the page on display@0, not an X desktop of separate windows:
  - the agent on the left;
  - on the right, the floor plan on top and the 3D view below.
- **Nothing to learn:** next to no buttons, one at most.
  - Touch and mouse do the obvious: drag to move, pinch or wheel to zoom.
  - The pen draws free marks on the plan and in 3D.
  - Walls are raised or lowered by dragging.
  - Generic doors, windows and furniture (boxes with a name) are dragged in place.
  - Anything harder, you ask the agent.
- **Drawing is input for the agent.** You draw over what's wrong and say so; the agent sees a
  screenshot with your marks, plus the plan's own data.
- **Modular, in the Unix spirit:**
  - the plan is a plain file (walls, openings, items), which the app shows and edits;
  - the agent's tools are small commands that read and change that file, and ask the app for a
    screenshot;
  - the app reloads the file when it changes.

## Inputs

- The owner's apartment: the walkthrough video, the three study-chair photos, and an earlier plan
  (v3, with its 3D and design scripts). All of it is in
  work/apartment-private/ and ~/dev/home-app. The owner, 13 December: agents may look at all of it;
  nothing of the layout goes into git, nor a published image, package or site. The result is seen at
  a URL, from a separate Dollyfile outside git that keeps the apartment's state, later hosted on the
  family wiki (~/family, another session's project).
- The owner's corrections, as ground truth:
  - the area by the toilet and shoe closet is the kitchen;
  - the living room and study were rotated in v1 and v2;
  - v3 is the latest attempt, and the owner still sees the layout as wrong.

## Done when (the first night)

- The app runs fullscreen in Chrome and Firefox, in the three-pane layout.
- The owner's plan is loaded from its file.
- You can drag furniture, doors and windows, drag walls and their height, and draw on both views.
- The agent answers in the left pane, sees the screenshot with the marks, and changes the plan
  through its tools.
- A browser test with the model mocked passes 10 of 10 alone per browser.
- One live session on OpenRouter has run before the key expires at 08:17 JST on 11 December.
- It is served locally for the owner, with a short "what to try".

## Progress

- 11 December, 00:10. The first night's done-when is met on feature/home-planner 1aba4aa88
  (work/home-planner, base 92d244444), served at http://127.0.0.1:9081/home-planner/.
  - Only demos/home-planner/ changed, plus one line each in demos/README.md and
    demos/run-browser-tests.mjs. No core changes.
  - Mocked test: 20 of 20 alone, 10 in Chrome and 10 in Firefox. Logs are in
    work/evidence-2026-12-10/home-planner/runs-3/.
  - Two live Sonnet 5.5 sessions cost $0.19. Their transcripts are only in work/apartment-private/.
  - Open items:
    - nothing persists across a page load (download keeps the plan);
    - a drag can lag up to 0.4 s;
    - furniture is named boxes;
    - there is no portrait layout;
    - the plan's open doubts are "?" notes in apartment-v4.json.
  - Godot can't pipe to Pi here, since pipes need fork. Pi runs in RPC mode, fed from a file
    through a small `follow` helper.
- Overnight, the agent continues with smooth drags and 3D navigation (frame times measured),
  about 8 generic furniture shapes, and a re-check of the owner's list. It reports by 07:30.
- 11 December, 06:06. The night's work is done on feature/home-planner 37e88fd73, served at
  http://127.0.0.1:9081/home-planner/. No core changes.
  - Smooth at 59–60 fps in Chrome and 58–59 in Firefox on gpu@0 at 1600x900. The longest gap
    between frames went from 1012 to 40 ms, and a drag shows at once.
    - The fixes: every shader made at start, no shadows, the 3D scene updated piece by piece, and
      the plan drawn as one picture.
    - At 1920x1080, Chrome on Xvfb holds 30–42 fps; an empty WebGPU page there manages 31.
  - Eight generic furniture kinds (sofa, bed, table, chair, wardrobe, desk, counter, plant), in the
    palette and in `plan add KIND`.
  - Also added:
    - the agent's changes light up yellow;
    - `undo` works as a word;
    - a phone layout puts the agent under the views;
    - asking to keep the plan offers it as a download.
  - Mocked test 20/20 on the last build. Earlier, Firefox stalled 3 of about 75 times under load:
    task firefox-boot-stall, reopened.
  - Four live sessions cost $0.17.
  - The plan's open questions are notes n1–n6 on the plan.
  - Not merged yet: main's pins need redoing at merge, and its images need a build.

## The owner's feedback on the first version (11 December, 07:40)

"I really like the minimal style! This is what I imagined." For the next version, today, by the
dedicated agent:
1. **The pen fails when drawing slowly.** Fast strokes work; slow ones don't. Fix it.
2. **Pen colours,** so the owner can say "I drew the closet in blue and the balcony in red". The
   agent must read the colours from the picture.
3. **Keep Pi whole:** terminal-like, with /model, /login and the rest, as in the Pi images,
   instead of OpenRouter hard-coded.
4. **No dragging to raise walls** ("I don't know why anyone would like to drag to raise walls").
   The most important feature is moving furniture around.
5. **One button for a file explorer:** see the available files and upload new ones.
6. **Build the owner's apartment with this tool,** from the videos, pictures and a layout sketch in
   ~/dev/home-app (private: only OpenRouter may see them; never in git, an image or a site).
   The next version includes the furniture too.
7. **One button to toggle an "object view"** of everything that can be placed in the apartment.
8. **3D mouse buttons swapped** (07:50): right-drag turns the view; left-click turns nothing, and
   selects and drags furniture or draws with the pen instead.
