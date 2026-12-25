# shakira: windows in space

- STATUS: OPEN
- PRIORITY: 50
- TAGS: cher,gpu,desktop

## The house (night to 25 December 2026)

The room is one of four now, in a house over the sea: two by two, or one over the other on an upright screen. From outside all rooms are seen
with their programs at work; a press goes into one, a window is dragged from room to room, the leader's `,` `.` `<` `>` go on without going
out. `p` before the house takes every window back together, to the time when none was open. Programs open where `opens N` says.

- The first picture is the house already: while the card's compiler has the kernel, the processor draws the rooms with the same functions
  (natively 1.5 ms coarse, 120 ms fine at 1920x1080) and a small kernel hangs the live windows in them.
- The doors into another place are gone (`door`, the leader's `e`): no program used them, and the kernel is shorter without.
- A window in a room nobody looks into is asked for a picture once a second, a small one 33 times a second.

Seen in the shell of the image: a `SOURCE` file is gone after the build unless a `FILE` row keeps it.

Since the first house (00:00 to the last build of the night):

- An upright phone: the house is a tower wider than before that scrolls under a finger; a finger that rests on a window lifts it. In a room
  the front window and the one before it stand over each other.
- One window's past says how long ago its picture is and what to do; a drag goes through it, on the window itself too. A window's last kept
  picture is what it still shows, so it stood behind itself like a double; it is left out until the window draws again. The first moment waits
  for the program's first picture as long as the house starts.
- `i` there keeps the picture seen as a PNG in `/workspace/pictures`, named by the window and how long ago it was, and hangs it framed.
- `e` (a finger: `programs`) offers the programs of `/etc/shakira/programs`; one opens in the room one is in.
- A room whose programs are not there yet says so (`starts N N N N`).
- The start: the house is drawn before its programs begin, the card's compiler is asked once three windows are there, and the kernel for slow
  devices only on one that is slow. Five pairs a size, old (house2) and new in turn, 25 December 02:00, load about 20, the first picture in
  ms after the page was opened: 390x844 at scale 3: none within 16 s, 8072, 8103, 5703, 3152 before, 2801, 2744, 2536, 2391, 2405 now;
  2560x1440: 16970, 5411, 6704, 6820, 7435 before, 5410, 6164, 5481, 12096, 4321 now. There most of it goes by before the window manager starts.
  Then the screen stands still for 2 to 6 s while the kernel is compiled (`work/swarm/needs/01-a-compile-holds-every-program.md`).

- A lost device ends the house at once and the terminal says to load the page again; before, the old text stood there until a key was pressed.
  Lost it was once on this PC's card (upright phone, b9bdce2e2, load 36; no reason in the logs), not in ten more starts of that build, nor in twenty of 2ee395887 (ten upright, ten at 1600x900). On Chrome's
  software adapter it is lost some two seconds after every start, before a large kernel is asked for; why is not known. To repeat it, in
  `work/swarm`: `SOFTWARE=1 TREE=$PWD/serve-01-house4 ./playcard bash scratch-01/room/fall.sh 800x620 soft 1` (headless Chrome with
  `--disable-gpu --enable-unsafe-webgpu`; the shell's log then says "GPU device lost: Device was destroyed.").
- What is written at the foot is 24 pixels high on a screen of 1600x900 (the list of all keys 20) and wraps into rows; a phone's is 15 to 16 CSS
  pixels. The programs' small pictures are strokes in `/etc/shakira/icons`. Titles on windows seen from outside stay small.

Checked on 5d49051fd (`work/swarm/serve-01-house5`, with the snow globe), 25 December 04:40 to 04:57: the browser test in Chrome at 2560x1440, one run, 265.6 s (the
test does not open the globe); the globe opened, shaken and wound until the sleigh flew, on a PC and upright; the frozen copy on both.

Before it, on 178ee6e50 (`work/swarm/serve-01-house4`), 25 December 03:55 to 04:15: the browser test in Chrome at 2560x1440, one run, 239.3 s; the native
tests of rooms (upright and 1920x1080, before the larger titles) and fingers; walks on a PC, upright and on its side.

Before it, on 2ee395887 (`work/swarm/serve-01-house3`), 25 December 03:15 to 03:28: `test/shakira-browser.mjs` in Chrome at 2560x1440, one run, 241.9 s; walks on a
PC, an emulated phone upright and on its side; the frozen copy again on the first two. Not run: Firefox, a real phone, sound, and the coarse kernel, which since
5af61b4ba is compiled only after a slow device is found: no slow device was at hand. Marked slow by hand (`/tmp/shakira/slow`, one run), the kernel
is compiled; that the room then draws with it has not been seen since that change.

## Moving in

What a program made elsewhere has to keep to, so that it can hang in a room unchanged:

- It opens a window (`tina_window_open` in C, `Window.open` in Mojo, or a toolkit on them) and never takes the display, the keyboard or the
  fingers from the page itself: the house holds the display, and a second `dolly_display_acquire` ends with error 10.
- It draws at whatever size the RESIZE record names, and goes on when that changes.
- It gives a new picture only after the FRAME record for the last one: seen small or from another room it is asked less often.
- On the graphics card it hands its picture over as a buffer (`surface N`), or writes the window's rows.
- It is one package that exports its command, and a line `NAME COMMAND` in `/etc/shakira/programs`; its picture is a line in
  `/etc/shakira/icons`. Nine fit, by their digits.

The snow globe (`swarm/snow-globe` e7b6051b6) keeps to all of it and is number 8, its recipe and sources unchanged; what it shares with the paper king,
`demos/bench/bench.hpp`, got the one line it needs (`seen`). The world of twenty lines of C (`swarm/sheet` ac40cda6b) does not: `main.mojo`
takes `Display()` for the whole page, and in the house it ends with "dolly_display_acquire: error 10". It also needs the C compiler in the image,
which made the image 484 MB instead of 359.

Only eight programs at a time get the graphics card, and one place is left when the house has started: a second snow globe beside the first says "no graphics card
for WebGPU"; closing the first makes room (`work/swarm/needs/01-eight-programs-on-the-card.md`).
Pictures a second at 1600x900 in the play room, alone on the card, load 27, 8 s each, one run: 33 before the globe, 29 with it.

What follows was written before the house; buttons and keys have changed since (README, `man shakira`).

## State

24 December 2026, branch `swarm/wm-3d`. Played through in Chrome 156 on this PC's card at 2560x1440 (`test/shakira-browser.mjs`): the desktop
tipped into the room, typing into a turned terminal, a line drawn on a turned page within 1.2 pixels of the pointer, glass, cards, the shelf,
a window behind the seat and the turn round to it, a window that breaks as it is closed, a window on the wall with the eye before it, the
fire, a shell taken out onto the terrace and typed into there, and two pictures hung from files.
The shell came up at its full width in six starts of six (it had stayed narrow now and then).

Last build: 9db73f372, copied to `work/swarm/scratch-01/shown-14`.

Doesn't work, or isn't known:

- Letters typed while a neighbour draws all the time take 50 to 100 ms, with single ones over 400 (Numbers below).
- More than some 127 keys sent at once are lost at the page's input ring.
- Pictures are chosen one file at a time by the browser's dialog; a file dropped on the page does nothing.
- Pictures, places on the walls and the hour are gone with the next start: nothing is kept.
- Firefox has not been run: here it is a snap, whose launcher gets no rights in the box the swarm's programs run in, and its binary
  started without it needs a newer glibc than this Ubuntu has.
- A real phone has not been used.

Under a finger, played in Chrome's phone emulation (3 pixels a CSS pixel, touch, this PC's card, so nothing about a phone's speed), 844x390 and
390x844: twelve buttons of 44 CSS pixels from the first picture on, drawn by the room, in one row or two; the hints speak of fingers. By finger
alone: into the room, looking round, straight before you, wall, terrace, evening, a picture, the fire, the next window, typing with the
page's Keyboard button, a title thrown at the wall. Upright the screen would be 2,532 pixels high, more than the 2,304 a frame may have: tina
makes it and its scale smaller by one factor (1109x2304), and the page gives a finger's place in the frame's own pixels. Missing:

- Upright, a window carried (not thrown) past the edge is out of sight: `wall` hangs it before the eye, a second press, `fetch`, brings it home; `front` brings it home at once. One thrown comes home by `fetch` at the first press.
- `front` on the flat desktop does nothing to be seen.
- The page's bar (terminal, Paste, Keyboard) is 26 pixels high; the paper king's own buttons are smaller still.
- On its side the web page's window shows its heading and little more.
- `past`, `shelf` and `glass` were not pressed in these runs, nor two fingers moved apart beside a window.

## What it is

A window manager whose windows hang in a room at night: a floor of oiled oak that mirrors, concrete walls the windows light up, and a wall
of glass to the sea, a moon and a town on the far shore. It begins as an ordinary flat desktop. A drag on the desktop tips it
into the room. A window is carried, thrown, turned, bent by its flight, made of glass; its program runs on and answers the
pointer or the finger where the bent sheet shows it, because the picture is drawn and the finger is looked up by the one function (`hit` in
`demos/shakira/sheet.mojo`). In Mojo on cher's and tina's sources, one kernel a pixel, no triangle.

What else is in it:

- a window's past: copies of its picture, one whenever it changed and three seconds went by, six at most, stand behind it; one is pulled forward;
- a row of windows on their feet on the floor: knock the first and they fall against each other;
- a window thrown up lands on the far wall, thrown to a side it hangs on that wall, thrown down it lies on the floor, on those that lie there;
- a window hung on a wall is gone to: the eye stands straight before it, and it keeps the keys;
- a picture of one's own on the wall, framed: the browser asks for the file; the next one hangs beside it;
- a terrace behind the glass, over the sea: the front window is carried out there; evening with a low sun, or night;
- a shelf on the floor before the seat, and a second side of the room behind it, with a fire in the wall;
- any program may bend any window, by a file of 25 by 17 heights (`bend.c` does: a flag, a roll, rain);
- a window may be a door: its program draws the whole screen from the room's eye, with depth, and the eye walks through, the other windows with it.

## Try it

```sh
npm run image -- shakira
npm run serve    # /shakira/
```

Drag the desktop. The leader is `` ` ``: Space room or desktop, 1-9 a window before you, a the arc, s cards, r the row, p the past, g glass, e the
door, w onto a wall, x out onto the terrace, o evening or night, h back before you, l onto the floor, d the shelf, i a picture of yours on the wall, B behind the seat, b turn round to the fire, t a terminal. On a phone's screen, or after the first touch, the room shows buttons for these.

## Numbers

- The kernel in Chrome at 2560x1440: 22.4 ms a frame as Mojo prints it, 1.8 ms with ifs and loops in place of its block number (`plain.c`),
  the picture equal in every byte (`work/swarm/needs/01-wgsl-loop-of-blocks.md`). That is the kernel before the room had walls.
- The start, 24 December, single runs of builds since 7472e6f85: the first picture, a flat desktop still without its programs, 4.0, 13.4, 4.0,
  5.4 and 2.4 s after the page was opened; the machine was busy with other builds and the spread is not explained. The room's kernels are compiled
  by a process of its own (`shakira --compile`) once that picture is shown; begun with the window manager they held it up.
- Key to picture, 2560x1440, 30 keys, median (nine of ten within): the terminal without the room 16 ms (21); in the room by itself 21 (28);
  with the web page, which stands still, 19 (26); with the city, which draws all the time, 94 (152); with all five programs 71 (125) and
  49 (242). Before the windows behind were held to four pictures a second while someone types: 258 with five programs. One run each
  (`work/swarm/needs/01-letters-behind-drawing.md`). Times taken before the key test was mended (dfc161841) are withdrawn.
- Keys sent without a pause: 60, 100 and 160 at once all arrive; of 240 the page's input ring refused 83 (`work/swarm/needs/01-keys-ring.md`).
- A point of a bent sheet is found again within 0.0002 pixels of where it is seen (`test/play.mojo`, natively).

## Not there

- A game's picture (SDL's window) goes up from the CPU each frame; only surfaces of the graphics card are copied on the card.
- The door has been seen with a still of a canyon only, not with a running program.
- The phone's tilt: Dolly gives none (`swarm/motion-0` has a design).

## Controls anybody knows (25 December)

The owner of house5: great, but the controls are weird; a complete environment that launches other programs too. Played as a stranger on it,
25 December 05:30, 1600x900, on the card. What was weird:

1. A click on a window moved all of them, so the next click at the same spot hit another one: what was typed went into the file browser.
2. A window dragged by its title flew on after it was let go, to a wall or the floor. Nothing stayed where it was put.
3. A double click on a title did nothing, there was no button for large or put away, and `x` and the titles were 16 pixels.
4. An edge could not be pulled.
5. The wheel beside a window zoomed and threw one out to the house; over a title it pushed the window.
6. A drag of the empty room swung it about its middle, not the eye.
7. A right click did nothing.
8. The pointer never changed its shape.
9. A long line of text at the foot in place of something to press; after a minute it hid the way out.
10. Three dense lines of keys; nine fixed programs, no search, nothing from amy.
11. A window behind the front one never knew the mouse. A flat desktop, cards, a row, a pile and a place behind the eye to stumble into.

Now each window hangs in a direction from the seat, on a round wall that goes all the way (`Hall.dome`): a click raises it along the eye's own ray,
so nothing on the screen moves. It is carried, sized at its edges, made as large as the screen, put away and closed as anywhere else. The arc,
the cards, the row, the pile, throwing and the turn to the back are gone. A bar, menus, hints and the finder lie on the screen (`front.mojo`).

## The house in one's hands (25 December)

What can an environment in space do that a flat one can't? It can stand in itself. In each room the house stands as a
model, and it is no picture of it: a ray that enters the model is scaled and goes on through the house's rooms, so every
window in it is live, and in the model's rooms the model stands again. "House" takes it before the eye:

- A press on a room moves the eye into the model. When the room there fills the screen, the eye is put into the house at the
  same place, and nothing is seen of it (`Hall.step_doll`, `Doll.on_its_way`).
- A window is dragged in it from room to room, and moves in the large house as it does; past the model's side it is in the
  hand at full size, and a window of the room dragged onto the model goes in.
- The wheel once more goes out of the house altogether, as before.

What else changed with it: what opens hangs before the eye, and the others move aside along the ring (`Hall.make_way`); before,
the eye turned to the first free place, for galculator that was the wall behind. A program that fills nothing of what it is given is known
at once to have one size.

The checks of hands, titles, edges and the model run natively in 20 s: `mojo build -D LOGIC test/hands.mojo` leaves the kernels out; with
them it takes 5 minutes.

## A system to use, and cables (25 December, evening)

The owner: more rooms, what the landing page has, amy, a text editor and a file viewer in, ClassiCube and the jumping jack out, usable by
somebody new; and it must be something nobody has seen. The one thing: **what one program puts out is pulled as a cable into another
one, and from then on the second works on it; change the first, or a number in the line between them, and all behind it follows.**

Built, natively checked (test/cables.mojo at 1280x800 and 390x844, test/cable-check.c), and not yet seen in Dolly when this was written:
- Rings and cables on windows, a loose cable to be taken, a box where one is let go in the air (README, "Cables"). A box on a picture shows
  what each thing would make of it before one chooses. The chosen file in adele, the film, and `COMMAND | pour` in a shell have a ring, too.
- Six rooms: home, amy, office, pictures, demos, workshop. What is large is a poster: its picture, fetched and opened when pressed.
- `store` (amy with pictures, by the rows of amy-guide), `view` (pictures, texts, PDF pages), adele with new, rename, cut, copy, paste, delete.
- A chain of boxes is kept with the house and opens again.

Decided: the house's own windows are drawn on the processor, since the graphics card has eight places (needs/01-eight-programs-on-the-card.md).
The editor is Neovim until `mariah` stands: one line in `/etc/shakira/edit`.
Open: Dolly has no process groups, so a box's line of several commands ends by its pipes, not by a signal.

Open: **the page stands still once, soon after the first picture.** R1 measured the served house (9433, 25 December): one shader has 321,000
letters, and Chrome reads it in one piece, 0.2 s of computing, 0.5 to 1.1 s by the clock at load 55 to 75; about 0.4 ms for each 1,000 letters.
The others have 27,000, 102,000 and 38,000. The large one should be `behind` (room.mojo): model, windows mirrored, floor, walls, sky and haze in one
kernel. The GPU module cannot divide a single shader. To do: several kernels of at most 50,000 letters, the haze and the sky first, since both only need a ray.

## For the next version

- `REQUIRES HOST motion@0` in `Dollyfile-shakira` once this branch stands on a base that has `host/motion` (it has none as of
  26 December). Until then `tilt.mojo` never finds `/dev/motion` and `test/held-browser.mjs` cannot pass; this version leaves the test out.
  The test must press through `phone()` of `test/browser.mjs`: `#gpu-display` lies under the page's `#display`, and Playwright's tap sends
  nothing in the installed Firefox (R2, 26 December). Look at the page's question on a phone's size.
