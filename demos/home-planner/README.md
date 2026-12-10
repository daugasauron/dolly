# Home planner

Plan a home with an agent, in one window: the agent on the left; on the right the plan from
above and, under it, the same plan in 3D (on an upright screen, a phone's, the agent is under them). Drag furniture
to move it, in either view, and draw with the pen to show the agent what is wrong.

## Images

- `home-planner`: the planner and its agent (Pi through OpenRouter), on gpu@0.

## Using it

- The agent asks for your OpenRouter key first; it stays in the tab. `/opus` and `/sonnet` in the
  agent's field switch the model (Claude Sonnet 5.5 by default), `/stop` stops it.
- Plan: a drag moves a piece, a door or window along its wall, a wall sideways or a wall's corner;
  on nothing it moves the plan. A piece moved shows how far it stands from the walls around it,
  and within 8 cm of a wall it settles flush against it. The wheel or two fingers zoom. A long press or the right button
  opens a palette: a sofa, bed, table, chair, wardrobe, desk, counter or plant
  ([`furniture.gd`](app/furniture.gd): a few low-poly parts each, at a usual size), a box, a door,
  a window or a wall; a dragged thing can be dropped in the bin that shows. A selected piece turns
  by its round handle, or by R, and its corners size it; Delete removes it. A double click on nothing
  brings the whole plan back in view, in either view.
- 3D: the left button chooses and moves a piece, or a door or window along its wall, as in the
  plan; the right button turns the view, the middle one (or Shift and the right) slides it, the
  wheel or a pinch go in and out, W A S D (or the arrows) move and Q, E (or Space, Shift) go down
  and up, all eased. A finger on nothing turns the view, two fingers slide it. The keys come to
  the 3D view while the pointer is over it or it was clicked last, never from the agent's field.
  Walls are moved in the plan; the agent changes their heights.
- Pen: the one button. With it on, a drag draws on the plan or on the walls and floor in 3D, in
  the colour chosen beside it (red, blue or green: "the closet in blue"), and a tap on a mark
  takes it away. Each thing said to the agent goes with a picture of both views as
  you see them, your marks on them.
- What the agent changes lights up yellow for two seconds in both views. Ctrl+Z, or `undo` in the
  agent's field, undoes the last change, the agent's too.
- The plan lives in the tab: a reload starts from the example again. Ask the agent to download it
  to keep it; the page offers it in its bottom left corner.

## How it works

- The app is a Godot project of scripts ([`app/`](app)) that `godot` runs from its folder:
  [`main.gd`](app/main.gd) lays out the panes and keeps the file, [`plan_view.gd`](app/plan_view.gd)
  and [`view_3d.gd`](app/view_3d.gd) draw and edit, [`agent.gd`](app/agent.gd) talks to Pi.
- The plan is a JSON file in centimetres ([`plan.gd`](app/plan.gd) describes it): walls with
  their heights, doors and windows on walls, rooms, items (generic furniture, or named boxes),
  notes and the pen's marks. The app shows the newest plan in `~/plans`, writes what you change to it, and shows at
  once what changes it. An uploaded plan is the newest; the example is written there at the first
  start, and a click on its line opens the page's dialog for yours.
- The agent's tools are commands: [`plan`](bin/plan) lists the plan, changes it (`set`, `add`,
  `rm`) and asks the app for a picture (`plan shot`), which Pi's read tool sends to the model; Pi
  also edits the file as a file. ffmpeg cuts frames from an uploaded video (the walkthrough
  skill).
- Pi runs in its RPC mode (`home-agent`). Godot's pipes to a process fork, which Dolly has not, so
  the app appends Pi's commands to a file that [`follow`](bin/follow) feeds Pi's standard input,
  and reads Pi's events from the file its output goes to.
- The image has no HTTP rows: the page's policy is the open one.
- On gpu@0, with a flat of 26 pieces and 25 walls, idle, dragging or moving in 3D: Firefox draws 58
  to 59 frames a second, Chrome 55 to 60 under Xvfb (45 on a machine under load; 44 with the sun's
  shadows, which are off). The plan is drawn into a picture of its own only when it changes, a drag remakes
  only what it moves, a piece of furniture is one mesh, and no shader is made after the start.

Test: `node demos/home-planner/test/home-planner-browser.mjs`, the model mocked.
