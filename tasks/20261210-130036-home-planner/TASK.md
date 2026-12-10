# Home planner: a one-screen app, agent on the left, floor plan over 3D on the right, draw on both to show the agent, drag and raise things; replaces newera

- STATUS: OPEN
- PRIORITY: 200
- TAGS: demo,design,gpu,agents

## State (10 December 2026)

Open. A dedicated agent works on it overnight, from 22:05 on 10 December. 3D New Era AI (newera,
apartment-planner) is parked.

## The owner (10 December 2026, about 22:00)

"I'm kind of done with this. I don't like the newera app. Too many buttons and stuff. I don't want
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

- The owner's apartment: the walkthrough video, the three study-chair photos, and newera's v3
  (`apartment.newera` and its plan, 3D and design scripts). All of it is in
  work/apartment-private/. It is private:
  - OpenRouter may see it (the owner, 10 December), no other outside service;
  - never in git, an image, a package or a site;
  - it reaches the app through the session's upload.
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
