# Home planner

Plan a home with an agent, in one window: the agent on the left; on the right the plan from
above and, under it, the same plan in 3D (on an upright screen, a phone's, the agent is under
them). Drag furniture to move it, in either view, and draw with the pen to show the agent what is
wrong. This is version 1.

## Try it

1. Open the `home-planner` image (its page, `/home-planner/`). The example plan shows a living
   room and a bedroom.
2. In Pi's pane on the left, `/login openrouter` and paste your key (Ctrl+Shift+V); `/model`
   chooses the model.
3. Upload your own plan through Files, or ask for one: "Draw a flat of two rooms, 7 by 5 metres".
   Ask for furniture ("a corner sofa under the window"), draw over what is wrong and say so.
4. Render shows the 3D view as a photograph; ask for a view from where you would stand ("show the
   kitchen from the door"). The first render brings Blender in, about a minute.

Not in version 1:
- The plan lives in the tab: a reload starts from the example again. Save it in Files.
- Renders take minutes (about two, more on a busy machine).
- Through the windows, a plain sky and ground; nothing of the home's surroundings.
- Claude through OpenRouter answers as Sonnet 5.5 or Opus 5.5 only; other models answer too.
- One floor; walls' heights are the agent's to change; USDZ files cannot be read (ask the shop for
  GLB).

## Images

- `home-planner`: the planner and its agent (Pi, in its own terminal), on gpu@0.
- `pi-pane`: Pi's terminal for a pane of the planner, drawn as Dolly's terminal draws.

## Using it

- The agent is Pi itself, in its own terminal on the left, as in Dolly's Pi images: `/login`
  takes a provider's key (`/login openrouter`; Ctrl+Shift+V pastes it), `/model` chooses the
  model, Escape stops a turn. A click on the pane gives it the keys; Ctrl+- and Ctrl+= make its
  text smaller and larger; what is selected in it is copied.
- Plan: a drag moves a piece, a door or window along its wall, a wall sideways or a wall's corner;
  on nothing it moves the plan. A piece moved shows how far it stands from the walls around it,
  and within 8 cm of a wall it settles flush against it; pushed into a wall it stops at the wall
  until its middle is past it; the wheel turns it while it is held, 15°
  a notch, in 3D too. Otherwise the wheel or two fingers zoom. A dragged
  thing can be dropped in the bin that shows. A selected piece turns by its round handle, or by R,
  and its corners size it; the arrows nudge it a centimetre (ten with Shift); Delete removes it. A double click on nothing brings the whole plan back
  in view, in either view.
- Four buttons at the plan's top right. Render: a realistic picture of the 3D view, by Blender
  (below). Files: what the app sees in `~/plans` (plans, uploaded
  photos, videos, a sketch), Upload for a new one, a plan's line to show it, a picture's to see
  it, Save to keep a file. Objects: everything that can be placed, dragged onto the plan or into
  the 3D view: on the left the real models (the wheel scrolls them), on the right a sofa, bed,
  table, chair, wardrobe, desk, counter or plant ([`furniture.gd`](app/furniture.gd): a few
  low-poly parts each, at a usual size), a box, a door, a window or a wall.
- Real models: a piece that names one (`plan set i4 model=sofa_02`; `models search chair` lists
  them) shows it in 3D at its real size, keeping its proportions (`scale=` makes it larger or
  smaller); the plan draws its footprint. The catalog, [`catalog.json`](app/catalog.json), has 20
  of Poly Haven's models (CC0) and four of IKEA's (a LÅNGFJÄLL and a ROSENTORP chair, a HEMNES
  dresser, an IDÅSEN desk), each file pinned by its SHA-256, and pieces made to measure:
  kitchen counters with or without a sink and a hob (in the order the options name them) and a
  range hood, a fridge, a washing machine, a flat TV, sofas (an L-shaped corner sofa too, with
  headrests and wide armrests) and an armchair, beds, a desk, louvred shutters (open or shut),
  wardrobes and cabinets (on a wall, glass doors; doors in pairs, their handles where they meet;
  any of them with shaker doors, a frame round a panel set back, and knobs),
  a bathtub, a toilet (tankless too), a washbasin, tables (round, half-round consoles, a shelf
  below), lamps (a table or floor lamp under a drum shade, a pendant drum or paper star), a
  computer monitor, curtains and trees (a conifer; decorated, a Christmas tree), which Blender builds at
  the piece's size ([`pieces.py`](app/pieces.py)), and three of Poly Haven's textures for
  renders: an oak floor, tiles and painted plaster. [`catalog.py`](catalog.py) writes the
  catalog again. A model comes into the session the first time a piece names it, Poly
  Haven's through the page's HTTP broker. IKEA's are in the package, since IKEA's server
  answers no other site's page; their meshes, which Draco compresses, are decoded then by the
  `draco` package's `gltf-undraco`, their WebP textures made PNG for Blender.
- Things you may buy: upload the shop's 3D file through Files (its GLB, which IKEA's 3D viewer
  offers, or glTF, OBJ or FBX; not USDZ, which this Blender cannot read) and ask the agent to add
  it: `models add ~/plans/FILE name=… category=… size=W,D,H` puts it in your own items,
  `~/items/catalog.json`, at the size the shop states, by one scale that keeps its proportions (a
  model made in centimetres or inches). The Objects view lists your items first, marked.
  Without a 3D file, photos, a screenshot or PDF of the shop's page, or the dimensions and
  materials in words do: the agent reads them and makes it to measure (`models make "NAME"
  kind=sofa size=W,D,H colour=#RRGGBB material=leather`, of the made-to-measure pieces' kinds),
  and may add Blender Python for what sets the thing apart (`script=FILE`: its legs, arms or
  buttons).
- Render, or `plan render` from the agent: Blender's Cycles renders the 3D view's camera, 1280
  wide in the 3D view's shape at 64 samples, its grain blurred away along its surfaces by
  Blender's compositor (this Blender has no denoiser); the picture covers the 3D view, the pen,
  its eraser and Clear all drawing on it, until Back to 3D at its bottom right (which asks first
  when the drawing is not saved); Save picture offers it as a PNG, drawing and all. From above,
  the walls in front are cut low. From inside a room (the 3D view's camera brought down into
  one, or the agent's `plan render from=X,Y to=X,Y`) it is a photograph at eye level, at the 3D
  view's eye height with a wide lens: ceilings, daylight through the framed windows with the sky and the ground outside, a soft
  warm fill, the tiles of floors, walls and ceilings (the Tiles view's, or the plan's: `plan set
  r2 floor=tiles`, `plan set w3 finish=#e8e4dc`, a wall's "bands" in the file), and the doors
  open or shut as the plan has them; `light=evening` renders it in the evening, lit by its lamps
  and a warm glow, the windows dark. A room "outdoors" (a balcony) has the sky over it and no
  glow. About two minutes; `quality=final` takes twice the samples and twice as long, for a
  picture to keep, `quality=draft` half, for a quick look. The first
  render brings Blender into the session (`amy install blender`).
- While the app works, a line over the 3D view says on what, how far and for how long: a render
  (its step, then Cycles' samples, with Cancel), a model coming or being made, Blender's first
  install.
- 3D: the left button chooses and moves a piece, or a door or window along its wall, as in the
  plan: a piece by its own surfaces (the nearest one under the pointer, not the box round it), a
  door by its leaf too (a hand over it: a click opens or shuts it). The right button turns the
  view, the middle one (or Shift and the right) slides it, the wheel (about a tenth a notch, in
  both views) or a pinch go in and out, the right button looks up as well as down, W A S D (or
  the arrows) move and Space, Shift go up and down, all eased. Standing in a room (the eye under
  the walls' tops), going out stops 20 cm short of the wall behind; an eye outside the room it
  looks into (come down outside the house) stays outside, the house's outside before it, walls
  whole and windows glass in their frames, as in renders from there. From over the walls, those
  between the eye and what it looks at show cut, 15 cm of them standing with the cut dark red, the
  rest a faint ghost; what is in them or hangs on them (doors, frames, glass, an arch, a curtain, a
  shutter) goes with them, in 3D and in renders. A wall's face looking out of the house is plain. Q and E lower and raise the eye 10 cm a press
  (held, it repeats), from 30 cm over the floor to far over the walls; its height shows in the
  corner, and Render takes it. Pieces overhead (a beam, a pendant: 180 cm up or more) show only
  while the eye is under them, as a cut-away from above, in the view and in its renders. A finger
  on nothing turns the view, two fingers slide it. The keys come to the 3D view while the pointer
  is over it or it was clicked last, never from Pi's pane.
  Walls are moved in the plan; the agent changes their heights.
- Pen: with it on, a drag draws on the plan or on the walls and floor in 3D, in the colour chosen
  under it (red, blue or green: "the closet in blue"), and a tap on a mark takes it away. The
  Eraser beside the colours takes away each mark it is drawn over; Clear all takes every mark
  (Ctrl+Z brings them back). Each thing said to the agent goes with a picture of both views as
  you see them, your marks on them.
- Tiles (left of Render): the surfaces of floors, walls and ceilings, Poly Haven's textures (CC0,
  pinned like the models), tiles that `models get` draws to their size and bond (subway,
  square, checker), paints, a mirror (metallic, it renders as one), and the person's photos of a
  surface (`models add PHOTO
  category=material size=CM`). One chosen, a click on the plan or in 3D lays it on a room's
  floor, its walls (each face that looks into the room), one wall (both its faces) or its
  ceiling, as the view's choice says; on walls, over their height or on a band between the
  heights given. The 3D view shows it, the render too.
- Doors as doors are made, in 3D and in renders: panels raised on both faces, lever handles,
  architraves round the opening (renders also line it); a folding one ("folding") folds in
  leaves about 45 cm wide against its side. A door hangs at its opening's start, or at its end
  ("hinge": "end"), and swings to its "side", with lever handles or round knobs ("handle":
  "knob"). A click on a door opens or shuts it, in the plan and
  in 3D; a sliding one slides: one of several "leaves", each on its own track, slides open to the
  opening's start (or its end, "stack": "end") or shut, a click on its place in the plan or on it in
  3D, the plan keeping where each stands ("slid"). An opening's "arch" (its rise in cm) lays an arched head of brick
  over it, as an old front door has. The plan keeps it ("open": true, false, or the degrees it stands
  open), and the render shows it so: a door's "panels" (2, 4 or 6) raise its leaf's panels on
  both faces, its "finish" (a tile or #RRGGBB) makes it, its lining and architraves oak or steel;
  an opening's frames a doorway in it, a window's its frame. A window's "blocks" (their
  size in cm) makes it glass blocks: frosted, in a grid of joints. `plan` names the pieces a
  curtain goes through, and where a room's outline has no full wall: a hole, a room open to the
  next, or one indoors closed only by a wall under 2 m (a room "outdoors", a balcony, may be).
- A piece without a model may wear a tile, its "finish" (`plan set i3 finish=paint_white`: a beam,
  a shelf), in 3D and in renders, and be an L: its "notch" (width, depth in cm) cut from a front
  corner, the right one as one faces it (a negative width the left one), as a closet's shelf
  turning a corner. A made piece's finish dresses its main material: a curtain printed with a
  photo tile of the fabric. A room's "ceiling_heights" (cm, one for each of its points) slope its
  ceiling in renders: under a stair, under a roof; its "floor_turn" (degrees) turns its floor's
  tile, planks the other way, in 3D and in renders, which lay a floor's tile alike. Renders light the lamps: a catalog lamp has a warm bulb in its
  shade, and a piece of kind lamp without a model (a downlight, a fitting) glows and lights the
  room under it.
- A model clicked in the Objects view shows its card: the model turning in a small view (brought
  or made first, which the busy line shows), its name, kind, real size, source, licence and
  author, the size of one made to measure (typed before it is added), and Add to plan. A piece
  clicked in the plan or in 3D shows its card too, with Swap model, Rotate and Delete.
- What the agent changes lights up yellow for two seconds in both views. Ctrl+Z, or `undo` said to
  Pi, undoes the last change, the agent's too.
- The plan lives in the tab: a reload starts from the example again. Save it in Files, or ask the
  agent to; the page offers it in its bottom left corner.

## How it works

- The app is a Godot project of scripts ([`app/`](app)) that `godot` runs from its folder:
  [`main.gd`](app/main.gd) lays out the panes and keeps the file, [`plan_view.gd`](app/plan_view.gd)
  and [`view_3d.gd`](app/view_3d.gd) draw and edit, [`agent.gd`](app/agent.gd) is Pi's pane,
  [`files.gd`](app/files.gd) and [`objects.gd`](app/objects.gd) are the Files and Objects views.
- The plan is a JSON file in centimetres ([`plan.gd`](app/plan.gd) describes it): walls with
  their heights, doors and windows on walls, rooms, items (real models, generic furniture, or named boxes),
  notes and the pen's marks. The app shows the newest plan in `~/plans`, writes what you change to it, and shows at
  once what changes it. An uploaded plan is the newest; the example is written there at the first
  start, and a click on its line opens the page's dialog for yours.
- The agent's tools are commands: [`plan`](bin/plan) lists the plan, changes it (`set`, `add`,
  `rm`) and asks the app for a picture (`plan shot`), which Pi's read tool sends to the model; Pi
  also edits the file as a file. ffmpeg cuts frames from an uploaded video (the walkthrough
  skill).
- Pi runs on a pseudo-terminal of [`pi-pane`](bin/pi-pane.c)'s, whose screen is Dolly's own
  terminal: Ghostty's terminal library drawn by the page's display driver
  ([`programs/ghostty/display.c`](../../programs/ghostty/display.c), compiled into it). pi-pane
  writes its frames to a file the app shows in the left pane, and reads the pane's size, keys and
  pointer from a file the app appends to (Godot's pipes to a process fork, which Dolly has not).
- Pi's extension [`home-planner.js`](pi/home-planner.js) sends a picture of both views and the
  app's words on them (the file, what is selected, the marks' colours) with what you type.
- Models: [`models`](bin/models) brings a model's files into `~/.cache/models`, checks each
  against its SHA-256 and turns JPEG textures into PNG (this Godot has no JPEG decoder);
  [`models.gd`](app/models.gd) loads each once with Godot's glTF importer, and the 3D view places
  copies. Renders: [`renders.gd`](app/renders.gd) writes the plan and the camera, and
  `render-scene` runs `blender -b` on [`render.py`](app/render.py), which builds floors, walls with
  their openings and glass, the models (boxes for the rest), the sky and the sun. Blender here is
  upstream's lite build: no denoiser (OpenImageDenoise needs ISPC kernels, which have no
  WebAssembly target). An edge-aware blur in Blender's compositor, guided by the normals and the
  colours of the surfaces, takes the grain away instead. Against a 512-sample denoised render of a
  lamp-lit room (the grain is what is left of fine detail over the reference's own, in levels of
  255): 32 samples 0.34 of grain, PSNR 37.0; 64 samples, the default, 0.16 and 40.2 at 2.3 times
  the time; 128, final, 0.08 and 43.2 at 4.6 times. A demodulated blur (the light passes blurred,
  the surfaces' colours kept) left less grain (0.08 at 64) but biased the light (PSNR 34).
- The image has no HTTP rows: the page's policy is the open one.
- On gpu@0, with a flat of 26 pieces and 25 walls, idle, dragging or moving in 3D: Firefox draws 58
  to 59 frames a second, Chrome 55 to 60 under Xvfb (45 on a machine under load; 44 with the sun's
  shadows, which are off). The plan is drawn into a picture of its own only when it changes, a drag remakes
  only what it moves, a piece of furniture is one mesh, and no shader is made after the start.

Test: `node demos/home-planner/test/home-planner-browser.mjs`, the model mocked.
