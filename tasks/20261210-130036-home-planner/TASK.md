# Home planner: a one-screen app, agent on the left, floor plan over 3D on the right, draw on both to show the agent, drag and raise things

- STATUS: OPEN
- PRIORITY: 200
- TAGS: demo,design,gpu,agents

## State (13 December 2026, 20:03)

Open, paused (the owner is out of tokens for the week). On feature/home-planner (worktree work/home-planner), not merged. The earlier app was dropped (owner, 13 December).

Resume here:
- Works, each step looped 20 of 20 or as noted. Real models in 3D (Poly Haven, CC0, pinned). Made-to-measure pieces. A shop's 3D file uploaded into the person's items (9a573763a). Things made from photos and dimensions (6053ece8d). Blender renders filling the 3D view, as photographs at eye level from inside a room, with textures (91a42c863, 19 of 20: one Firefox run lost to the host's OOM killer, tasks/20261213-102559-firefox-render-memory-runaway).
- Unverified: the polish commit after 91a42c863. It adds the outside seen through framed windows, curtains, the eye looking a little down, `quality=final`, and the potted plant in place of the cone (in the apartment's plan). Its loop was cut for the round and the pause: 8 of 10 passes in Chrome, 0 of 10 in Firefox. Measured on /home/ at low load: eye level 34 s, `quality=final` 58 s, the cutaway 21 s.
- The open layout questions are the five notes on the apartment's plan, shown in the app, and in work/apartment-private/home/README.md: one measured length to fix the scale, and four placements to confirm. Nothing of the layout goes into git.
- Next: finish the polish loop (work/home-planner/build/hp-runs.sh in a unit with `-p MemoryMax=12G -p MemorySwapMax=0`, with build/hp-guard.sh against a round's lint; 2 more in Chrome, 10 in Firefox). Then the merge decisions for the coordinator: the branch, and the home image (local only, work/apartment-private).

What to try: http://127.0.0.1:9081/home/ is the owner's apartment, with no upload (a local image from work/apartment-private, never packaged or published; its README says how it is rebuilt). http://127.0.0.1:9081/home-planner/ is the app empty. In either, Pi takes the OpenRouter key by `/login openrouter` and a paste. Then:
- Ask for furniture: the catalog has Poly Haven's models (CC0) and pieces made to measure.
- Upload a shop's GLB through Files and ask Pi to add it at the shop's size.
- Give Pi photos and dimensions of a thing to buy and ask for it made to measure.
- Render shows the 3D view by Blender; `plan render from=X,Y to=X,Y` shows a room as one standing there sees it.
- The first render brings Blender into the session (239 MB, about a minute).

The open layout questions are notes on the apartment's plan itself, shown in the app, not here: nothing of the layout goes into git.

The worktree's dist/ hard-links about 5.2 GB of images built in work/night-1201, the ones this branch does not rebuild. Deleting either tree's copy leaves the other's. A build that writes a linked file in place changes both, so the links go (a plain copy, or a rebuild here) before either tree rebuilds those images.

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
