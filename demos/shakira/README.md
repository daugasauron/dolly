# shakira: windows that hang in the rooms of a house

A window manager over `/dev/win` (aretha@0) in Mojo on tina. Every window is a sheet of paper or glass in space, its
program running in it. They hang round the seat, each where it was put; a press goes through the bent sheet to the program.
Titles, edges, double presses and the right button do what they do on any desktop. The windows light the floor and each
other and are seen in both; glass refracts what hangs behind it. A program asked for that is open comes to the front, whatever way it is asked for (`same.mojo`); a
second one is opened by its title's menu. The editor takes the viewer's place, and a window that closes leaves nothing behind.
A bar, menus, hints and the finder of programs (installed
ones, amy's and files; `C-x` twice removes one installed there) lie on the screen itself.

The house has six rooms, three by two, on a phone two by three. In each room stands the house itself, small (`doll.mojo`): the same rooms with the same
windows, live, for a ray that enters the model is scaled and goes on in the house (`entered` in `sheet.mojo`). Taken before the
eye, a press on a room in it moves the eye into it, and by then it is the house; a window is carried in it from room to
room, or out of it into the room round it, where it is as large as life. In the model's rooms the model stands again.

From outside (`arrive`) the house is cut open: a ray comes into a room, to a wall cut through, beside the house or to the
water, which mirrors it. Only the window in use is asked for a picture with each of the house's; the others that are seen take turns,
and one that is not seen draws nothing (`Hall.feeds`).

The card's compiler needs some seconds for the kernel. Meanwhile the processor draws the room with the same functions (`Stage.sketch`),
coarse and then finer, and a small kernel hangs the windows in it, so the house stands and answers from the first picture.

The house's programs start one after the other: those of the room before the eye first, the others' when nothing else is at work, on a
phone when one enters their room. Until then a picture of each hangs in its place (`stills/NAME.png`, by the command's name).

- `room.mojo`: the kernels. A pixel is a ray; no triangles, no textures, one storage buffer of pictures with their halves.
- `sheet.mojo`: the scene's words, and `hit`, where a ray meets a sheet. The kernel draws with it and the program finds
  the finger with it, so the two cannot disagree.
- `stage.mojo`: the device's buffers. `hang.mojo`: springs and the bend's waves. `hall.mojo`: layouts, hands, the eye.
- `supply.mojo`: what is fetched after the first picture, and in which order.
- `shakira.mojo`: the loop. A window's surface is copied on the device; a frame file's damaged rows go up from the CPU.
- `test/words.mojo` holds the finder to the words of cher's, [`enya/test/words.txt`](../enya/test/words.txt).
- `test/look.mojo` draws the room to a file on this machine's own device, without Dolly.

## Cables

What one program puts out can be what another one works on. A window whose program puts something out has a ring at its right edge
with a cable in it; let go in the air, a box opens there and asks what the cable should go to (`apps/box.mojo`): one line of the
shell, run by a process of its own, its output a picture or a text in the window and in that window's ring. A number in the
line can be pulled; the box runs again, and so does each one behind it. Pulled off its left ring, a box reads nothing.

The programs hold the truth, the room only draws it. A box's folder is `/tmp/cable/N`: `run` (`RUN STATE CODE IN OUT PATH`, PATH the
file its output is in), `line` (the number of the box it reads, then its line), and `want`, which the room writes when a hand has
plugged a cable in. The room starts each program with `CABLE=N` in its environment; one that shows a file calls
`box_pours(N, path)` (`apps/cable.h`), and has a ring. `cable.mojo` is the room's half: ends, ropes and the hand.

## What the room offers a program

Any window of `/dev/win` hangs in it unchanged. A program (the window's own or another) that wants more makes the
window's folder, `/tmp/shakira/window/ID` (`mkdir -p`; ID is the window's number in `/dev/win`), and uses what it needs of:

| File | Who writes | What |
|---|---|---|
| `kind` | the program | one word: `paper`, `glass` or `object`: no strip, no rim, nothing where the picture's alpha is 0 (colours multiplied by alpha); or `picture`: that, carried wherever it is taken, and it stays on its wall (`picture.c`) |
| `shape` | the program | 25 by 17 32-bit floats, row by row from the top left: the sheet's height over its plane in the window's pixels, toward its front. Written again it moves; pointer and finger follow it |
| `stands` | the program | with `object`, for a thing that walks by itself: 4 32-bit floats, one `pwrite`: x, y (its middle, over the floor), z in the room and its picture's height, metres |
| `eye` | the room, after each frame it draws | 32 little-endian 32-bit floats, one `pwrite`, below |

`eye`, in the window's own pixels from its middle, x right, y up, z out of its face:

| Floats | What |
|---|---|
| 0-2, 3 | the eye (z below 0: it is behind the window); the window's width |
| 4-6, 7 | which way is up in the room; the window's height |
| 8-10, 11 | toward the lamp; how deep the room is, 0 the flat desktop, 1 the room |
| 12-14, 15 | the floor's height, the window's scale, the window's pixels to a metre; the window's turn about the vertical in the room, radians |
| 16-18, 19 | the screen's right; its width in pixels |
| 20-22, 23 | the screen's up; its height |
| 24-26, 27 | the screen's back, away from what is seen; the picture's focal length in screen pixels |
| 28, 29-31 | 0; the window's middle in the room, metres (as in `places`) |

A press in the window is a ray, too: from the eye through (x - width/2, height/2 - y, 0).

**To stand in the room as a thing**, write `object` to `kind` and each frame draw what stands there as that eye sees it
through the window: the plane z = 0, from (-width/2, -height/2) to (width/2, height/2), is the near plane's rectangle.
In any engine, with n a small near distance and e the eye: `frustum(left = n(-w/2 - ex)/ez, right = n(w/2 - ex)/ez,
bottom = n(-h/2 - ey)/ez, top = n(h/2 - ey)/ez, n, far)`, the camera at e looking along -z. What is behind z = 0 stands
in the room behind the window's place, what is before it comes out toward the eye, as far as the window's edges reach.
No depth picture is needed: walked around, it is drawn from there. It is a frame behind the room.

**To walk about**, write `stands` as well. The window is then a pane the room turns to the eye wherever the thing goes, so it has
no thin side; it takes no place among the windows, is mirrored in the floor and keeps the light from it. The program holds the
thing's place and turn in the room itself: draw it with its own turn less the pane's (float 15), tilted by the up of 4-6.

At `depth` 0 draw it as in an ordinary window.

`/tmp/shakira/places`, once somebody made it empty, says after each frame where things are, in metres, y up from the
floor, the front window's place at x = z = 0, the eye at z above 0: `ear X Y Z` and the direction it looks in, then for
each window `window ID X Y Z`, its middle, the direction its face looks in, its width and its height.

`/tmp/shakira/windows` lists the windows, `ID TITLE` a line, the front one first.

`/tmp/shakira/command`, then SIGUSR1 to the process in `/tmp/shakira/pid`: a line each of `tidy`, `letters N` (the text's size,
percent), `house`, `room N`, `name N TEXT`, `window ROOM [ANGLE RISE WIDTH HEIGHT HOW] COMMAND`, `poster` with the same words (only the program's picture, until it is pressed), `past`, `glass`, `evening`, `night`, `home`,
`bring PACKAGE`, `shell PACKAGE`, `shows COMMAND` (what the window with the keys has come to show),
`run [KEYS] NAME | COMMAND` (a program in the room before the eye, or its window that is open: what is typed until its window opens goes there, also what the
window with the keys has been sent behind the first KEYS records of them),
`look YAW PITCH NEAR`, `front ID`, `shelf ID`, `close ID`, `hang ID X Y Z YAW PITCH` (in screens' heights, radians). The same lines,
in `$HOME/.config/shakira/house`, are how the house was left; `/etc/shakira/house` is the one it begins with.

## Run it

`npm run image -- shakira`, then `npm run serve` and open the image `shakira`. Its keys are in `man shakira`.

## Images

- `shakira-build`: shakira, the window manager, as a package.
- `shakira-apps`: the house's viewer (`view`), amy with pictures (`store`), and `box`.
- `shakira`: the house, its six rooms furnished.
- `shakira-film`: the film of the room of pictures.
- `agents-repo`: Dolly's repository as it was on 24 December 2026, a project for the editor.

The image holds what the first picture and the first programs need. The others are packages: while their pictures hang, the
house fetches one after the other with amy, first what was pressed, then for the room one is in, then the rest
(`supply.mojo`; `/etc/shakira/needs` says which command needs what). A picture's title says how far its program is.

In its rooms: home (a photograph, a shell, the files), amy, the office (GridCraft, WordCraft, DeckCraft), pictures (a film and
PhotoCraft; `film.mp4`: from the street into the reef, filmed in the demo of six worlds), demos (the city of its own code, the land of twenty lines of C, a
page in Ladybird) and the workshop (Neovim, System Monitor, Python). What takes long to fetch is a poster.
