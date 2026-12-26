# Furor: an office after hours, and seven tools

- STATUS: OPEN
- PRIORITY: 50
- TAGS: feature,demo,swarm

Branch `swarm/furor`, program and image `furor` in `demos/babel`. The owner, 25 December: "I also want one where you're in an
office, and you can break anything, and choose different tools to do so."

Nothing in the room is swapped for a broken twin. All of it is convex cells bonded to each other and cut where they are hit, each
by its material (`cells.h`); Box3D moves what comes loose. Everything is recorded, so the last blow plays again slowly (F), and
the evening runs backwards until the room is whole (R).

## What it is now: the machines in the office are the machine's

Each of the two machines is a process, each cable a pipe, and the screen on the wall shows the bytes that reach it. What one breaks
in the room breaks in the machine, and `kill` in a shell breaks it in the room.

- A cable sawn through stops the bytes. Its reader reads its end; its writer waits with what it holds, until the loose end goes into
  a socket or to another end (E).
- A blow kills the machine's process. A process killed from any shell bursts its machine.
- When a reader is gone for good, its end runs up the cable as a spark, 2.5 m a second. Only when it arrives is the pipe really
  closed, and the writer dies of SIGPIPE. That delay is this demo's; the kernel would close it at once. Sawn before the spark comes,
  the writer lives.
- Enter types at the desk's monitor. The lines in `/tmp/office/left` and `/tmp/office/right` are what the machines run.

Played in Chromium at 1280x720, by a scripted hand: the cut, the end plugged into the wall, a blow on a machine, other programs typed
at the desk (`cat`, `cat /dev/urandom`, `cat /usr/bin/*`), `kill` (143, and 141 for the writer), a ball that takes the wall off its
bars, the spark (amber, then flight, both 141), and all of it back with new processes after R. At 412x839 by finger: the cut.
Natively only: a cable cut before the spark, which saves its writer. Not tried: Firefox, a real phone, the package's build.

- `posix_spawn` with a process group is refused in Dolly (ENOTSUP, by design), and every machine ended with 127: `cable.c` tries
  again without the group.
- By finger nothing happened to a thing he had to walk to, unless he already looked at it: "turn to it" lasted one picture.
- Tonight's room is slower. In one session, in the order old, new, new, old (load 60 to 65): 62, 86, 91, 68 ms a picture. The card has
  no more to do (7 to 12 ms); the time goes by while the picture is handed over.
  With both machines idle (`sleep`) it is 62 to 68 ms against 84 to 91: what costs is that the two programs run, not the wall. Two
  remedies were measured, load 62 to 80, and neither showed a gain: amber writing in 32 KB pieces (100 to 112 ms, old room 87 and 88)
  and a wall that takes only as many pictures as the room draws (100, 113, 102 against 83, 97, 99; taken out again).
- The first package (furor5) had no `/bin/sh`: neither machine ran, the wall stayed black. All plays before it were in the default image,
  which has one. The recipe installs `posix` now, a refused start shows its error, and the browser test looks for both programs and
  for moving dots on the wall, from the package.
- The ruin, natively, six different crashes of three pianos, sum of the ms a sixtieth over 18 seconds: the room before tonight 89,
  tonight's 89; two sixtieths a step from 300 moving pieces on (was 600) 75; and at most 10 breaks a thing by falling (was 26) 55 against
  79 in the same minutes, 3129 pieces instead of 4929. One crash alone says nothing: the same room gave 75 to 111. In
  Chrome at 1280x720, two pianos, one session, load 77 to 88, order old new new old: a picture took 107 and 116 ms before, 105 and 89
  after; a step 51 and 89 before, 46 and 55 after. The right way, but two runs each, and still far from smooth.
- What a picture in the ruin waits for (Chrome, 1280x720, load 92 to 104, two runs): 95 and 104 ms a picture, of them 4 and 6 the
  program's own; 0.08 MB are handed over in one call, and the rest is that call. Fewer or smaller uploads cannot help. A step takes 41
  and 52 ms: that is what makes the ruin move slowly. Nobody has measured either on a PC with nothing else to do.
- Letting the rubble sleep sooner is no way out. Natively, six crashes of three pianos each, sum of the 18 seconds' ms a step: as now
  45.2 and, repeated, 42.5; still after a third of a second instead of one 40.7; asleep at 0.2 instead of 0.08 44.8; both 45.9. The
  worst second is about 7 ms a step natively, against 41 to 52 in Chrome beside the other builds.
- The coarse squares after a crash were the smears on the glass partition, not the wall behind: a noise in 3 cm cells, seen only where
  the sun strikes the pane, and that is once the blinds are down. They are streaks on a turned axis now.
- The speckle round the lamps was their glow, 20 points turned differently at every pixel. It is made with the haze now, at half the
  picture's size, and smoothed with it.
- The place of a blow never reached the shaders, only its time: struck panes showed no powder and no hair cracks, a struck desk screen
  was merely black.
- Once in three plays a ball was not thrown at a press. Ten of ten were on the same path afterwards; the cause is not known.

## Try it

    npm run image -- furor
    npm run serve                 # then /furor/

## Found on the way

- What broke was seen broken only in the film. In play a cell's death reached the card only by way of `show_time`, so each pane,
  wall and slat stood there whole beside its own pieces. The native view had hidden it: it asked the simulation who was alive, not
  the rows the card reads. It reads the rows now.
- A blow gave every shard the tool's whole speed: some 80 Ns out of a hammer that carries 6. Pieces now share what the tool has.
- A thrown ball moves 18 cm a step: past a pane between two steps if it meets the frame first. Its whole way is looked at now.
- A bat aimed at a mug stopped on the desk it stands on. What the eye is on is hit; what stands loose about the place as well.
- A key or a click during a swing was thrown away. It waits until the hand is free.
- Box3D reports at most what one asks for: a bursting pane alone fills 96 contacts a step. The blind is torn by where the ball is.
- In Dolly no ray met anything loose: 0 of 126 things about the eye, natively 126. `emmintrin.h` made `__m128` a `v128_t`, which
  is a vector of integers, so Box3D's `{0.5f, ...}` became 0. Chainsaw, aim and the bat beside a bottle all hung on it, and I had
  mended two of them in the game first. The tower's `stones_ray` picked the right stone in 337 of 848 rays; with the header
  mended in all 848 (checked against every stone's faces, without Box3D). The native harness could not show it: it runs real SSE.
- Four shards that trembled, wedged, kept some 940 pieces awake for good. What stays within 2 cm for a second is still now.
- One step in the second after a second piano: 22.7 ms in Dolly, 11.8 natively. More threads were slower on a busy PC (README).
- The pictures in a ruin wait for Box3D, not for the card: at 1600x900 under load 52 the card took 5 to 9 ms, a step 25 to 69.
  A step on a thread of its own beside the picture gave smoother pictures but took longer (40 ms against 15 to 29), so all fell
  at half the speed. It runs beside only where the last step took 30 ms.
- While more than 250 pieces are awake, those under 30 cm meet only what stands fast. Natively 338, 74 and 66 pieces were awake
  after the first piano instead of 606, 501 and 468.
- By finger only a tap did anything: the saw could not be held to a thing. A finger that stays 0.25 s holds the tool, two walk.
- One first click was two blows: its release and the pointer's capture both counted.
- A loose piece cut again near its old place was held by the building once more, so it was not weighed: 21 of 1099 pieces kept the
  weight and centre of what they were cut from, one 20 times too heavy. They rocked for ever and kept hundreds awake.

## Next: a step of 16 ms

Natively, processor time of a step from 20 angles (the crash is chaotic: one run says nothing). First second after the second piano: 9.2 ms
(+-0.9); a quarter is pairs, half contacts, a quarter solving. Cracked but joined, the two pianos are one body each with 371 and 279
shapes, and carry about 40 % of the contacts. Most pairs do not touch.

- Tried: cells under 25 cm in such a body meet only what stands fast: 6.8 ms (+-0.9). A hint, no proof; not in.
- To try: a cracked thing collides as fewer shapes while it holds together. A blow must still meet the piece one sees. Counted first: where a
  cell's parts are all still in the body, the uncut cell could stand for them; the pianos would need 188 and 167 shapes instead of 371
  and 262. That is some fifth of all contacts at best, not the whole way to 16 ms.

## Open

- A real phone; nobody has listened to the sound.
- At the merge into the round: the guide test's `inner` list must name furor's packages (`babel-build` and what it brings).
- What a frame costs with the card to itself.

### Where a step's time goes (25 December, 15:00, native, two pianos one after the other, load 50)

In the second after the second piano: 9.0 ms a step; pairs 1.1-1.7, contacts 2.8-3.1, solving 2.5-3.8, making and moving pieces 0.8-1.0.
A piece costs 0.03 ms to make, a blow 4.6 ms at most: making them over several pictures would gain a tenth at best. Contacts are found
once a step, so more than 600 falling pieces take steps of 1/30 s, solved as finely as before: 6.4 and 5.8 ms a sixtieth. With a second thread
4.9 and 4.4. The crash is the same with every number of threads.
Beside a slow step the picture stood still until it landed; it now glides between the two last poses at the pace the steps land.

In Dolly (15:56, load 50-60, priority over image builds, the faster of two runs of each step, six angles of two pianos; mean, worst angle):

| ms a sixtieth of a second | 1st second | 2nd | 3rd | 4th |
|---|---|---|---|---|
| furor3, first piano | 9.7, 12.1 | 11.7, 14.4 | 7.8, 10.9 | 5.0, 8.2 |
| now | 6.5, 7.0 | 6.3, 6.8 | 6.1, 7.2 | 3.4, 5.0 |
| furor3, second piano | 12.5, 13.7 | 14.5, 16.0 | 10.0, 11.8 | 6.6, 9.6 |
| now | 9.2, 13.8 | 8.8, 10.6 | 9.4, 12.4 | 7.5, 11.3 |

Two threads are slower in every cell (now, second piano: 10.9, 10.8, 12.1, 9.9); to be measured again on the round's system. A step in Dolly
takes 1.5 to 2.4 times the native one; the 36 to 51 ms seen in the game are that step while the picture and a load of 60 to 100 take the
processors. In the game at load 81 to 97, old and new by turns: 11.2, 10.4, 10.8 sixtieths a second before, 16.2, 13.1, 11.1 now.
No measurement on an idle PC exists: the swarm never leaves it idle. Also tried: reusing contacts over 10 and 20 cm in place of 5 gained a tenth
at most, and was left.

As much breaks as before (native, 28 angles, cells made in the first second, first and second piano; standard error 30 to 65): furor3 1393 and
1246; with steps of a thirtieth and coarser touching 1327 and 1124, over four seconds 8 and 14 % fewer. Half as many steps report fewer blows, so
in such a step a blow counts as 1.3 times as fast (`EAGER`): 1381 and 1301, over four seconds 1 and 9 % more; 1.7 broke 9 and 12 % more.
A ball passed the small parts inside a cracked piano, because it ignores the category of splinters: they have one of their own now.

With `EAGER`, in Dolly at load 70 (six angles, mean of each second, old rule and new in one run): first piano 11.5, 12.9, 9.0, 6.1 and
7.1, 7.3, 6.2, 3.4 ms a sixtieth; second piano 14.6, 16.7, 12.2, 7.3 and 10.8, 9.9, 9.1, 7.2, single steps of a thirtieth up to 54 ms. Pieces
in the first second 1492 and 1473, 1270 and 1317.

A thing that has broken 26 times by falling is left alone; a thrown ball fell under that limit too and broke 42 pieces off a cracked piano. A ball
has its own limit now, 120: 113 pieces (native, 105 throws). The wrecking ball breaks and costs what it did.

`serve-09-furor4` (18:16) holds all this. Both tests pass in both browsers, the tower's in three parts at two sizes; the frozen copy was played at
1280x720 and in a phone's shape: hammer, piano, ball, film, all put back. Open: a quiet PC (`scratch-09/quiet-furor.sh`), threads on the round's
system, a real phone, the sound.

### In the landing's window, and what might surprise (25 December, 18:30)

On an emulated phone (412x839, the card "The office"): first picture 5.0 s after the tap, tools 52 px upright and about 46 sideways, words at the
top, Back closes it. Not tried: a real phone, Firefox, "Put it all back" in the window.

Two ideas, the coordinator chooses: (A) after the third piano the floor gives way and one lands in the office below, whole again; one office is
517,000 of 1,200,000 corners, so it is built anew in the dark, 0.66 s natively. (B) A fuse box: lamps and screens die, sparks light the room.

### The floor gives way (25 December, 19:20)

The coordinator chose A. After the third piano the floor cracks, groans and lets go from there to where the visitor stands (`fall.h`); he falls
beside the desk and the rubble, sees the hole recede, comes through the ceiling of the same office one storey below and later in the evening, and
one more piano comes after him. Nothing on the page says so. "Put it all back" stops at the lower office, whole; the film shows the arrival from
the room's other side, not the upper floor's breaking: that office's record is gone when the lower one is built.

- No slices: the lower office is built on a thread of its own while the card goes on drawing the upper one from its last state. In Dolly at load 50 to 65
  0.78 and 2.70 s, lit 1.19 and 4.04 s after the dark began (1280x720), on the emulated phone 2.17 and 4.95 s; 14 black pictures of it, since 5.
- Native: from three places 3 m apart he always falls (173 to 199 steps after the bell), twice the same; back at step 0 all 1146 cells stand, slab
  and floor whole; forth again nothing stands elsewhere. The worst step is the crack, 46 to 51 ms: all that lies on the floor finds it anew.
- Found by playing: once he fell for ever, because "between two storeys" was read from his height and the step on its own thread had passed it
  first. It is a flag now.
- The test rings five times where three are needed: a ring that comes too early on a busy PC is lost, one too many only comes down below.
- Two mistakes the plays and the native count found: under the lower office's third piano the floor held (an early return), and once mended he fell
  before it had cracked, because the ceiling's pieces were still listed.
- An older mistake, in `serve-09-furor4` too: each ring began the wait for the piano anew, so whoever rang faster than about once a second
  (22 rings in 15 s, native) got none at all. A ring while one is coming no longer counts.
- Long plays from source in Dolly, a bell every few seconds, "put it all back" and the film between: emulated phone 412x839 four storeys in 185 s,
  the next room standing after 0.56 to 2.36 s, lit after 1.11 to 2.68 s. 1280x720 before the bell was mended: 0 storeys in 185 s and again in 140 s (that
  time the script put all back 51 steps after the crack); after it: 1 storey in 140 s, standing after 3.28 s, lit after 3.63 s. No page errors, no hang.
  The room is built on a thread of its own while the fall is drawn, so nobody sees it stand still; under this load the dark lasts up to 3.6 s.
- In the dark one saw past the edge of the floor: a lit strip of the next room's wall, and the town. What lies past that edge is now black (`past` in
  `office.wgsl`). Seen gone from below and from above the ceiling.
- A ring in the first ten seconds of a play on this busy PC can be lost, the program not being up yet: the scene waits 18 s, the browser test rings five times.
- The rubble hung evenly through the lower room: the ceiling's boards threw 10,000 crumbs in eleven steps, up and sideways, and pushed the rubble's own
  720 out of the list of 12,000. On the way in a break now throws a twelfth of its crumbs, and the rubble falls as a stream under the hole.
- Nothing of the upper rooms stays (native, eight storeys, one put back): 137.6 MB live after the third storey and after each one to the eighth. Before
  that it grows (99.5, 125.9 MB) with the longest recording, whose list is used again. In a browser not measured yet: `scratch-09/furor-accept.mjs`.

### On the new version (25 December, 20:00)

`serve-R2-demos1` against `serve-09-furor4`, the same source, turn about, two pianos (`scratch-09/furor-versions.mjs`). They look and behave alike,
no page errors. Milliseconds a step while the ruin moves:

| shape, threads | new (load) | old (load) |
| --- | --- | --- |
| 1280x720, 1 | 20.6, 26.3 (60, 60) | 42.7, 45.3 (66, 74) |
| 1280x720, 2 | 21.3, 18.3 (65, 63) | 42.8, 43.4 (66, 68) |
| phone 412x839, 1 / 2 | 36.0 / 36.6 (71) | 39.0 / 39.7 (59) |

Not slower, and perhaps much faster; how much a PC this busy cannot say. A second thread no longer costs, and gains nothing sure: one stays.
First picture 4.4 to 5.5 s new, 3.9 to 5.9 s old.

### Late pictures (25 December, 21:30)

Asked for: every picture later than a screen interval in a crash and in the fall, and its cause. `scratch-09/lags.py` times the parts of each picture,
`hw/phases.c` the same natively. The load was 36 to 77 and the card was shared, so handing the picture to the card is late in most pictures (over 8 ms in
1567 of 2047) and says nothing about furor; what follows are the program's own parts.

| cause | before | now |
| --- | --- | --- |
| "Put it all back" built the room again in one picture | 952 ms, seen as 1049 ms | built on a thread beside the pictures; the tool goes with the eye |
| A physics step in a crash (native 9 to 11 ms; 15 to 24 with the floor falling, 41 to 51 once after the crack) | in the picture up to 30 ms | beside it from 7 ms on, where pictures come fast |
| The hole in the ceiling and the piano made in one step | 15.4 ms native | 6.5 ms: the hole a step or two earlier |
| Film, back and tool keys waited for a step to end | the picture waited too | only the wish waits |

- Crumbs, pieces broken in a landing: 1 ms on average, 10 at most (native). Freeing the old storey was on the thread already.
- Not explained: one picture of 3476 ms and one of 615 ms, in two plays, all of it in handing over, with nothing new to send.
- The hands are read again after the steps, so a turn during a step is seen in the same picture.
- From mouse move to turned view, load 36 to 77: 60 to 174 ms in a whole room, 116 to 422 in a crash, 48 to 335 on the storey below (ten each). No
  measure of furor before the PC is quiet; before the change the measurement read the wrong canvas, so there is nothing to compare with.

## For furor7 (the coordinator's play of furor6, 26 December, 03:30)

- After "Put it all back" the furniture stood and the big screen stayed dark. The code starts both programs again, but only once the room
  is built anew, after the furniture is seen standing. Either he looked in between or it is a fault: `scratch-09/furor-putback.mjs` tells.
- The three lines after a crash are riddles. One plain sentence instead: what broke, which program ended, what to press.
- The speed of the ruins, first measured on a quiet PC: `scratch-09/furor-quiet.sh`.
- The opening: 33 s or less under load.

## 26 December, 04:22: furor6 as a visitor meets it on the PC (Chrome, 1600x900, load about 55)

- The page had opened after 1.7 s; at 6.7 s it still said "The lift goes up ...", at 7.4 s the room stood, wall lit, both programs running.
- Hammer, three pianos, a charge and two balls: 4.0 ms of a ruin picture are the program's own, 77.5 ms the whole picture, 402 ms the longest; a physics step takes 37.5 ms. The earlier 95 and 104 ms were at 1280x720 and load 92 to 104, with other blows: no comparison.
- The charge ended `amber` with 141, and the floor gave way. The next room stood after 1.87 s and was lit from 2.26 s on; rubble falling with him tore its cables, so `amber` ended there with 0 (its input had ended).
- After the fall a large dark slab hid the right third of the new room. By the source it is most likely the piano that is meant to come down after him (`fall_on`, 100 steps after the landing); in the phone's play it lay flat. Left as it is.

## 26 December, 04:24 to 04:27: furor6 on a phone's screen, and after R (Chrome, load 62 to 65)

- **Phone's screen (390x844, 1082x2202 dots, this PC's card):** passed. The page had opened after 2.2 s, the room stood at 4.5 s. The first tap, not aimed at a cable, took him to the left one with the saw. Ruin: 29.5 ms a picture, 268 ms the longest; 8.7 ms a step. A real phone has not been tried.
- **After R both programs do run again.** A piano on the right-hand machine, R at 11.2 s: furniture standing in the picture begun 3.6 s after R, right-hand lamp red and the wall showing its last picture still at 5.6 s, both running at 7.9 s. Only the gap is to mend.
- In that gap the wall shows a frozen picture: "The room is built again, then its programs start" (`abc8678cb`) says so. Not played yet.
- **Firefox:** the first part was red because the snap's Firefox does not start in a box; it says nothing about furor. `scratch-09/screen.sh` starts it by its own program now; the wall part is queued again.
- The browser test's new check after R (piano part) has not run yet.
- **The phone's first tap (04:38, source `c551c53a8`):** a finger in the middle of the floor; he goes to the left cable, saws it through, `amber` ends and the desk says so. But he sawed at the picture's lower edge, half under the tools: he counted as arrived as soon as he faced the cable, before he had looked down. He now waits for both; not played yet.
- The desk's sentence is cut off at the right in that picture, since the screen stands half outside it.

## 26 December, 05:30: furor6 in Firefox, and the first tap on a phone once more

- **Firefox on this PC's card, furor6's package:** storeys green in 140.6 s, piano in 75.1 s (3,168 pieces, put back 1,312). The wall part was red at its last check only: the test read the terminal's screen, and "cat has ended with 143" had rolled off it. It reads a file since `f097f1ada`; its repeat is queued.
- **No WebGPU:** seen in a Firefox without the card's libraries: "The office needs WebGPU, and this browser gives none", and a shell.
- **First tap on a phone (source `3d68d6466`, Chrome, 412x839):** he looks down, saws in the middle of the picture, then raises his eyes: the wall stands still in mid-picture, the desk's sentence is whole.
- **Wall part in Firefox, 05:35:** green in 61.8 s with the test that reads a file. All three parts have been green in Firefox once.
- **The new check after R in Chrome, 05:36:** red by its own mistake. That piano also takes the wall down, so `amber` ended with 141, not `flight`; after R both ran again (processes 125 and 126). It accepts either now; to be run on furor7.

## 26 December, 07:05: furor7 (`serve-09-furor7`, from `15c0717bc`) played; not to be linked, furor8 follows

- Green: wall in Chrome (64.3 s) and Firefox (62.9 s), piano in Chrome (85.1 s), a visitor on a phone's screen (room after 2.8 s, 26.5 ms a picture in the ruin, 163 ms the longest). The sentences after a crash are there.
- **The gap after R was not the rebuilding.** R ran the film back to the room's first step, so also through the seconds before the first blow in which nothing moved. It now jumps over them; "All goes back, then the programs start again" stands from the press on. Seen from source in Chrome: programs running in the picture begun 6.1 s after R, although nothing had moved for 9 s before the piano.
- After that play the mark became the first blow (it was the first deed, and a sawn cable is none). Compiled, not played.
- **Piano part red in Firefox by chance:** a piano breaks another thing every time, there the cable, and `amber` ended with 0. The test now kills `amber` at the desk first.
- **The ruin in Firefox: 17.0 ms a picture, 1 % over 33 ms**, at 1280x720 and load about 50. Chrome at the same size took 32.1 ms (05:36, load about 30), its own work 2 to 4 ms in both. So a good part of what a ruin waits for is Chrome's, not furor's.
- **R once more, from the first blow (07:09, source `ca70153b8`, Chrome):** both programs run in the picture begun 3.8 s after R; no still stretch. furor7's storeys part in Chrome: green in 135.4 s. furor8 is built from here.

## 26 December, 07:52: furor8 (`serve-09-furor8`, from `4b92e570f`), first plays

- **Piano part green in Chrome (93.5 s) and Firefox (120.9 s)**, with the check that kills `amber` at the desk and finds both programs running after R.
- **A visitor on a PC (Chrome, 1600x900, load about 60):** page open after 2.1 s, the room in the picture begun at 5.1 s. Ruin: 72.3 ms a picture, 4.2 ms of them the program's own, 331 ms the longest; 29.2 ms a step.
- **A visitor on a phone's screen (Chrome on this PC's card):** page open after 2.8 s. Ruin: 25.5 ms a picture, 152 ms the longest; 10.8 ms a step. A real phone is still untried.
- The ruin on a PC in Chrome is not faster than furor6's 77.5 ms by more than one run can show. It waits for a run on a quiet PC.
- Wall and storeys in both browsers: queued, not played yet.

## 26 December, 09:00: where a ruin's picture goes in Chrome on the test display

- **A bare page without Dolly costs the same** (`scratch-09/furor-bare.mjs`, 1600x900, load 23 to 25): 28.6 to 30.4 ms a picture, of which Chrome's graphics thread runs 27.6 to 29.9 ms, with a WebGPU canvas or without one.
- **furor's ruin** (`scratch-09/furor-where.mjs`, load 82 to 92): the same thread runs 24 to 29 ms a picture, and 26 to 30 ms in the calm room; the rest of the 41 to 64 ms it mostly waits for a processor. furor's own work is 2 to 3 ms, the GPU Worker's 1 to 2 ms, the card's 4 to 9 ms by its timestamps.
- So a picture at this size can't come faster than about 30 ms on this display, whatever is drawn. What furor itself could reach is still to be measured, with the canvas's 1600x900 points in a small window.
- **The GPU Worker of 7c4c306ee brings nothing sure:** in the order old, new, new, old 45.3, 41.4, 48.4, 63.8 ms. A batch starts 0.2 to 0.4 ms after it came with either. `MAP_READ` is used only when a picture is saved. furor8 keeps its Worker.
- Wall part of furor8: green in Chrome (59.8 s) and Firefox (66.5 s). Storeys: queued.

## 26 December, 09:05: the ruin without the test display's price (Chrome, load 19 to 25, one session)

Same canvas (1600x900) and the same movements of the mouse; the small window is 400x225 with four points to each of its own, and furor is told scale 1, or it takes itself for a phone (`scratch-09/furor-where.mjs`, `old@4` and `old`).

| in turn | ms a picture in the ruin | longest | ms a step |
|---|---|---|---|
| small window | 17.2 | 48 | 3.6 |
| large window | 36.0 (37.8 by furor's own count) | 109 | 6.8 |
| small window | 16.7 | 56 | 4.7 |
| large window | 32.8 | 143 | 4.8 |

- In the small window a ruin of 3,582 cells keeps the page's 60 pictures a second. That is the page's ceiling, so furor itself may be faster still.
- Under load (82 to 92) the large window had needed 41 to 64 ms. How the owner's screen does has not been measured.

## 26 December, 09:09: furor8 is ready to be linked

Its whole browser test has been green once in both browsers: piano 93.5 and 120.9 s, wall 59.8 and 66.5 s, storeys 130.5 and 131.4 s (Chrome, Firefox). A real phone and the owner's own screen are untried.

## 26 December: the walls break, and the ball is in the hand

The owner, after an hour with furor8: "More stuff should be breakable, including the walls. Especially with the demolishion ball, that should break the walls."

The office is now one storey of a tower. Outer walls and the hall's wall are brick, the east wall is boards on studs with a store room behind it, and the town stands behind every hole. A wall is one body until it is struck; the bricks are laid only about the place (`walls.h`), so an unbroken wall costs nothing.

One holds the ball's remote at the start. The first press brings the ball in from outside through the wall one looks at; while the button is held it goes where one looks. Too near a wall to break it, it draws back first. It goes round the posts.

What each thing does when struck. Natively each of 933 bodies got six blows of the hammer and one hard one (`scratch-09/hw/everything.c`); the ball was seen in Chrome or natively where it says so.

| Thing | Hammer, bat, extinguisher | Ball |
|---|---|---|
| Brick walls, the wall under the window | plaster comes off, then bricks | a hole wider than the ball; what has nothing under it falls (Chrome) |
| Board wall | torn paper and gypsum, a hole | opened between the studs, both sides (Chrome) |
| Door, its frame | splinters, comes off its hinges | the same (natively) |
| Glass wall, big screen, monitor, glass board | cracks, shards | shattered (Chrome, the screen) |
| Bars of the glass wall, window frames, blinds, pipes, radiator, posters, ceiling rails | loosen at their holds and fall after some blows | torn off |
| Ceiling panels, lamps | break, fall | fall when the wall beside them opens (Chrome) |
| Carpet squares | come up, more of them with a harder blow | come up under it |
| Desks, stool, cupboards, shelves, cabinets | wood splinters; metal comes apart after some blows | thrown over (Chrome, the cabinets) |
| Machines | burst, and their process ends | the same |
| Cartons, folders, paper, plant, cups, clock | pushed, torn, broken | thrown |
| Pipes in the store room | come apart; the open end sprays for 14 s | the same (natively) |
| Posts, floor, slab, west beam | chips, dust, a mark; they stand | the ball goes round the posts |

A blow now also weakens what it does not break, so a desk gives after a few. Six blows of the hammer moved or broke everything but the seven posts, floor, slab and beam, three shelf uprights in one of the runs, and the rubber plugs of the cables.
