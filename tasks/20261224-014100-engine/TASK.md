# Gorge: an engine whose worlds are one file each, with gates between them

- STATUS: OPEN
- PRIORITY: 50
- TAGS: demo,gpu,phone

A world is one function in a file. The graphics card makes 38 to 70 million triangles from it in the tab, and the program
draws them with traced light. Six worlds: a street at night in the rain, a coral reef, a canyon with a temple cut in its end
(after the Treasury at Petra), a pine forest in the snow under northern lights, a cavern lit by crystals, a minster with
coloured glass. Each has a gate into the next, through which one sees it. In each a bell leads from one dark lantern to the
next; when all of them burn, the world changes. `demos/gorge`, Rust on wgpu over `gpu@0`.

![The street](street.jpg)
![Its four lanterns burn, and the sun rises](dawn.jpg)
![The arch at its end opens on the reef](gate-city.jpg)

These three are from Chrome, in Dolly, on 25 December: a walk with the W key only, which lights the four lanterns, sees the
morning and ends in the reef.

![All six worlds are lit](ending.jpg)
![The cavern, its last lantern lit](cavern.jpg)
![The minster](minster.jpg)

These three are from Chrome too, a day earlier; a walker inside the program played them.

![The temple's door opens on the street](gate-canyon.jpg)
![The wreck](wreck.jpg)
![Lanterns, placed by lines of text](lanterns.jpg)
![Thrown by a C program](thrown.jpg)

**These last four are the program run natively on this PC, not in Dolly.** In the last one the engine drew positions the C
program had saved; the two had not run side by side.

## Why it is worth a look

- Nothing is downloaded or uploaded: compute shaders mesh the function at four levels of detail.
- The card chooses what is drawn: the program sends the same few dispatches and indirect draws whatever is seen.
- Light is traced while it runs, so a sign, the sun or the sea behind a gate lights what is round it.
- `~/gorge/city.wgsl` is the street. Save a change and it is made again around you.
- `echo 'lantern on 60 1' >> ~/gorge/things.txt` puts a lantern there. A script keeps one for each running process, a C
  program throws crates that roll down the rock: three files are the whole interface (`man gorge`, `src/things/gorge.h`).
- One build for desk and phone: a phone's screen takes a coarser world, 262 MB on the card in place of 992 MB, and holds one at a time.

## How to try it

    npm run image -- gorge
    npm run serve     # then open the image gorge

## Numbers

Chrome on an RTX 5070, 25 December, 03:04 to 03:10, other programs beside it (load 9 to 12). Pictures a second, the size it chose to draw at, and
the card's milliseconds in one picture near the end.

| | 1280x720 | a phone's screen, 1064x2304 |
|---|---|---|
| street | 29.4, 1280x720, 21.38 ms | 45.9, 904x1958, 16.63 ms |
| reef | 49.6, 1280x720, 6.52 ms | 61.9, 1064x2304, 1.88 ms |
| canyon | 56.9, 1280x720, 2.90 ms | 62.0, 1064x2304, 5.23 ms |
| snow | 54.8, 1280x720, 7.07 ms | 61.4, 1064x2304, 3.47 ms |
| cavern | 52.8, 1280x720, 2.77 ms | 61.7, 1064x2304, 2.38 ms |
| minster | 55.2, 1280x720, 3.63 ms | 61.6, 1064x2304, 3.01 ms |

An empty WebGPU page of 1280x720 in the same browser reached 42.4 before and 41.0 after, so on this screen the browser itself is part of the
limit. The phone's column is this PC's card with the phone's screen and settings, not a phone.

Memory on the card: 992 MB a world on the PC, two held; 262 MB on a phone, one held, to which its screen's pictures add about 110 MB (reckoned from their
sizes, not measured).

## Played

On 25 December in Chrome, each from an empty profile, on the image of commit 2844d4de1 (`demos/gorge/test/gorge-gpu-browser.mjs chromium ...`):

- `straight`: the W key only, from the start: four lanterns, the sunrise, the reef.
- `worlds`, and `worlds small` on the upright phone's screen: a walker inside the program, on foot through all six worlds, every lantern, every gate, the ending.
- `sunrise`, alone and among other plays, at 1600x900 and on the upright phone's screen: a picture every half second round the last lantern. The street is whole in all of them.
- `fingers` upright and `lying`: by touch alone, a lantern, the lamp, the next world by its button, a gate by taps.
- `early`: taps and keys while the opening picture stands, twelve different moments. `next`: every world by the N key.

![Upright](phone.jpg)

On the image before it (2f6bdda25) half the street was missing for a moment while the view turned to the sunrise. After a turn little is known to be
hidden, and one picture asked for 7.2 million triangles with room for 6.0; what did not fit was left out, and some of it was still marked as drawn. Now the
second pass adds up first what it would need and draws all of it coarser in the same picture (`cull.wgsl`, `weigh`). Natively a turn of 180 degrees from
one picture to the next is whole in the first one, in all six worlds; the cost is not measurable (7.5 and 7.6 ms against 7.6 and 7.7 before).

On the image of 05v who held W alone could come to stand behind the street's gate for good: of twenty places across it four, at a sponge right behind it, and four more
passed the first lantern too far off to light it. Now no coral grows in the gate's width as far as the first lantern, the sand is a little wider there, and that lantern stands
in the way. `gorge x.png 320 180 1 1 reef enters` walks from the twenty places at 60 and at 20 steps a second: all light it after 4.8 to 5.4 s, none stands before it.
On the image of commit bfeed20b8, 25 December, 05:18 to 05:21 in Chrome: `straight` on the PC and `straight fingers` upright by thumb, held from the start, light the four
lanterns of the street, go through the gate and light the reef's first two; `next` opens every world. The other plays above were not repeated on it.

## What the sunrise costs, and what was tried

Measured natively on 25 December at 1600x900, drawn in full, while others used the card (so single runs differ by up to a factor of two):

- The shading is about two thirds of the picture's time, and nearly all of that is the mirror rays: with them left out the frame took 6.9 ms, with them 17.5,
  one run after the other. Shadows were 2.3 ms, probes 1.7, fog 0.2: none of them can bring a quarter.
- Half the rays, every other cell in turn: ten short runs of each alternately, medians. The sunrise 12.77 to 10.49 ms (18 % less), the night street 11.82 to
  10.46 (12 % less). At the sunrise the puddles' edges get darker blotches. Not taken: less than a quarter, and visible.
- In Chrome an empty WebGPU page reaches 27.4 pictures a second at 1600x900 on this test display, and 42.4 at 1280x720. The street's 21 to 24 at 1600x900 are
  near that, so there the display is most of the limit. What a real screen gives has not been measured.
- Not done, since nothing was built: the line at the foot of the picture ("ALL LANTERNS BURN ...") is small at 1600x900. In `page.rs` the size 0.8 of what is
  told would become 1.6.

On the image of 2844d4de1, 04:07 to 04:14, load 13 to 23: the street 35.5 pictures a second at 1280x720 (14.1 ms on the card), 45.9 with the upright phone's screen
(drawn at 904x1958, 15.6 ms); the other worlds 38 to 47 and 35 to 58. The table above is the image before it, on a less busy machine.

## A film of the walk

`gorge x.png 1920 1080 1 72 city walk=PICTURES,SOUND` (natively, `still.rs`) draws the walk with W at a sixtieth of a second a picture, however long each takes, with
the page's own steps and sound; raw pictures and samples go to two files or pipes. In the reef the test's walker leads on.

## What does not work, or is not known

- No real phone and no Firefox has run it. The phone runs are Chrome's emulation on this PC's card: they say nothing of a phone's
  speed, nor whether its browser keeps the page.
- Behind the reef's second lantern W alone ends at a rock, 7 m before the third: there one has to turn, as the arrow says.
- The street costs the card several times what the other worlds do: its wet road and its glass are mirrored by rays.
- On a phone's screen the next world is made when one goes through a gate, behind its opening picture; on a PC it stands already.
- The sounds have been checked for their level only; nobody has reported listening to them.
- Only the 16 brightest placed lamps light their surroundings, without shadows; the bounced light doesn't know of placed things.
- In the five worlds without rays, water mirrors only what the picture has; past its edge it shows the probes' light.
- A saved change makes the whole world again, not the changed part.

## What it needs of Dolly

The first start: shaders compile for seconds and hold up other programs' work on the card (`work/swarm/needs/05-first-start.md`).

## More detail: what looks old, from stills at 1920x1080 (25 December, 05:30)

The owner finds the worlds good and wants the details pushed a lot further. What a player sees, the largest first; the card's time for the two places of each world
(`places.sh`, drawn in full, load 30) beside it. The limit is 60 pictures a second at 1920x1080 on this card.

- **Snow, 7.4 and 7.6 ms: the weakest.** The firs are stacked plates with a pointed skirt, no needle on them. Shadows are cut out with scissors, and teal. Under the trees
  nothing lies: no twigs, no tracks, no crust. The wall of ice is a curtain. The cracks in the lake are scribbles of one width.
- **Street, 12.6 and 9.6 ms.** People close up are dolls: hair in rings, legs of two pipes, boots like capsules, a coat without a seam behind. One dark grid of tiles on
  every pillar, even on the window bars. Awnings chewed at the edges. The upper walls bare: no pipes, meters, posters, no variety between houses. Goods in shops are blocks.
  The pavement empty: no leaves, no covers, no stains, no strip for the blind.
- **Cave, 4.3 and 5.8 ms.** Its walls are blots of colour without relief; mushrooms are flat green paper, one shape; crystals shine without an inside; the floor is one tone.
- **Reef, 6.2 and 4.4 ms.** Sea plants are stiff paper blades; one speckle lies over rock, sand and coral alike; the sand has no shells, no tracks.
- **Canyon, 5.0 and 4.2 ms.** Rock is a painted flow of lines without depth; the stones lying about are few, and flat.
- **Minster, 6.9 and 6.5 ms.** Pews with melted corners; glass of lozenges without a figure; walls without wear at hand's height, no candles, no books.
- **All six.** The fine grain is one repeated cube of noise with a diagonal weave to it. Shadows are equally sharp at the foot and ten metres away. Nothing small casts one.

### What was done about it (25 December, from 05:30)

- **All six.** A shadow's edge widens with the distance to what throws it (seven looks for the blocker, then the eight samples along the face's own plane). The cube of noise has
  other steps (4, 8, 15, 23 instead of powers of two), which took the weave out.
- **Snow.** Firs with boughs: a compute pass sorts the trees by distance for the eye and for each shadow, the vertex shader sets up to 260 boughs a tree, needles and snow are worked
  out per pixel (`wgsl/trees.wgsl`). Straw at the lake's edge, ridges cut by the wind, a cliff with ledges and a broken top, ice that has split in plates with frozen air below it.
  The hut's windows (frame, curtains, a plant on the sill) and the lake's shore are drawn to the pixel: decided by the mesh's corners they had teeth.
- **Street.** Trousers, shoes, a coat with folds and a vent, finer hair. Bricks, tiles, concrete and plaster laid stone by stone with a worn edge each; bills on the pillars; the ribbed
  yellow strip, leaves, gum, tar and an iron cover on the ground; a chemist's with full shelves and aisles; kerbs of stone.
  A café with panels, prints and guests; television sets each with a programme. The rooms behind the panes stood three times in every shader that asks for the street's surface, twice
  that in the mirrors: written once, the mirrors compile in 6.2 s where they took 10.4 (Chrome, nothing cached, load about 25 both times).
- **Cave.** Ledges and cracks, beads of lime, puddles, fallen stones; mushrooms with gills and a ring; crystals with flaws inside.
- **Reef.** Ripples, shells and starfish on the sand; corals with their single animals; patches that grow into each other; round arms on the sea plants.
- **People.** A hand with fingers round the handle, a knitted scarf, shoulders without an edge, skin with red and pores. Bushes of single leaves.
- **Minster.** A saint in every window of the aisles, whose colours lie on the floor. Wheels and stands of candles (`chandelier`, `candles`: new words for things), pew ends with a carved panel, books, an arcade of two orders, hewn blocks.
- **Canyon.** Thin beds, pits and cracks up close, in stretches; the top of a bed is bright and its underside dark, as light from above makes it.
- **Whoever is held between rocks** is asked with his own short steps whether he can leave. Asked with one stride of 30 cm, as before, somebody
  stood still for good in three of four runs, once in each (about 11000 starts in the snow a run, at a player's pace); asked with his own steps in none of four.
- The C compiler (92 MB) is out of the image; `throw` is there ready built.
- **The mirrors' shader without books, leaves and drops** (a shader of its own for `reflect_`) was tried and left out: 5.6 to 7.3 s to compile against 6.9 to 7.9, and all of them together took as
  long (15.4 to 18.3 s against 16.5 to 18.6, Chrome, nothing cached, load 62 to 70). The version before the details takes 16.1 to 20.3 there, so they cost no waiting.

Walked natively in all six worlds at four frame times: every lantern is reached and every gate gone through.

| 1920x1080, ms on the card, far / near | before | with the details |
|---|---|---|
| street | 12.19 / 12.54 | 14.42 / 15.38 |
| snow | 6.66 / 7.20 | 8.27 / 8.51 |
| minster | 5.91 / 5.33 | 7.11 / 5.56 |
| reef | 6.11 / 5.70 | 6.30 / 5.83 |
| canyon | 5.35 / 4.57 | 5.82 / 4.89 |
| cave | 5.33 / 5.16 | 5.50 / 5.30 |

Natively, the lowest of three runs in turn, load 21 to 25, other plays on the card beside it (25 December, until 07:49). Without the saints, the finer people, the bushes' leaves and the canyon's beds,
which came after.

Measured again until 09:24 with the saints, people, leaves and beds in it, at a load of 51 to 57, where the runs of one place differ by up to three times: before / after, far and near, the lowest of three:
street 11.74 / 16.15 and 10.68 / 13.17, snow 6.11 / 7.39 and 6.69 / 12.44, minster 5.64 / 5.91 and 5.77 / 6.28, reef 7.58 / 6.02 and 6.02 / 5.44, canyon 5.35 / 5.46 and 4.53 / 4.52, cave 4.98 / 5.15 and
4.69 / 4.99. The street is the only one near the limit of 16.7.

Everything together, image of 7f947e9c7, one run of 60 pictures a place (08:57, load about 60, others on the card): street 12.45 / 11.74, snow 7.48 / 8.13, minster 5.96 / 5.32, reef 6.62 / 5.72,
canyon 5.35 / 4.59, cave 5.34 / 5.32. Single runs differ by up to a quarter; the table's columns can be compared with each other, not with this line.

## The card has no memory left (25 December)

Opened beside a job that held 10.4 of the card's 12.2 GB, gorge ended after 0.24 s: `wgpu error: Out of Memory`, a panic, a shell prompt.

- The test `full` gives the page's GPU Worker a card of a chosen size: what finds no room is refused as WebGPU does it, an invalid object and an error in the scope round it. On the image
  before (11:21) it ended with the same words, status 134, at 1700 MB; with room for all it held 2299 MB at 2560x1440.
- Shadow maps and light volumes are about 60 MB of the 992 a world takes, its triangles about 720. So less is taken in the order of what frees the most: the second world; a phone's
  triangles, light and shadows (263 MB a world); half the picture's width and height; triangles of 16 cm (128 MB). Natively at 1280x720 the four look nearly the same.
- Before a world is made, as much as it will take is asked for and given back (`Settings::fits`), so that no shader is compiled for a world without room. What is refused later, by a
  larger window or because another program took it, is noted by the device's error handler, and the world is made again smaller where one stands.
- `full` passes on the image of 1da7826f9 (13:13): 1221 MB held with room for 1700, 449 of 700, 214 of 400, 203 of 250; the window grown on a full card; no room, and room again. The card was
  really full once meanwhile (12:07): the street was walked to the end on it, and a first world refused after it was asked for showed a fault that the test had not, mended in d33a86f6a.

## N, less detail on a slow card, the canyon and the cave (25 December)

- N is remembered: the next world is made on, as fast as ten pictures a second allow, with a count, and one is in it as soon as it stands.
- What costs the same at every picture size is left out in four steps by the card's own time (`less`): fewer rays for the light, coarser triangles, shadows by turns, mirrors every
  other picture. `GORGE_SLOW=8` shows what a card eight times slower gets.
- Two short lines at the start, gone after 2.5 seconds of walking. Mushrooms with whole caps, lichen that glows, pillars without teeth at the foot.
- The canyon's passage has a channel for water along both walls, niches with a god's block in them and what is left of a paved road.

## The cave's hall and the reef (25 December, afternoon)

The two weakest worlds by eye. Checked natively and in Chrome's shader compiler; what is played in Dolly stands in the index.

- Cave: the hall's fog is thinner and the glow-worms light its walls, so that one sees how large it is. Wet stone shows the crystals and the shaft. Mushrooms stand in groups that light
  their ground. The lake's rays go on through the coarse field where the picture ends (`//@ glances`, `glance.wgsl`), and what a mirror shows gets the air of its way once, not twice.
- Reef: the sun's net of threads on sand and rock, shelves of plate coral, brain corals whose ridges have one width and wind, soft corals that bend in one swell.
- The black disc over the arch was the whale from straight ahead: its round lay along the player's way. It now goes across.
- The shelves held whoever walked the reef (the walk by itself never ended). Near the way they begin over one's head; since then every lantern and the gate at four frame times.
- 1920x1080 on the PC, old and new in turn beside other plays: mostly less than 0.5 ms apart, at most 1 ms more. What a phone's settings cost more is not shown: the numbers vary by a factor of two.
- Firefox 162.0.1 on the image of 1da7826f9 (14:14): all six worlds by N, a lantern lit, 116 s, no WebGPU errors.
- The image of 5bb29370d (15:28) was not handed over. The plate corals had taken the reef to 62.4 million vertices of 58: past 60 m from the start it stayed at the coarser mesh. The play `straight` failed on it.
  Shelves now stand only within 11 m of the way: 47.0 million. `gorge room` (native, `still.rs`) makes all six worlds with a PC's and a phone's settings and fails where one does not fit; the street is nearest its limit, 93 % of its clusters.
- On that image in Chrome: all six worlds by N, and the round on foot from the street, 30 of 30 lanterns and six gates, 316 s.

## A stranger's phone stood still for a minute (25 December, evening)

R1 saw it on the landing: the first picture, then nothing. Repeated with an empty profile, the processor slowed four times, load 70: 59 and 67 s from the first picture to the next moving one. The card's programs were being
compiled, and gpu@0 lets nobody draw meanwhile (`work/swarm/needs/05-one-program-compiles-and-all-wait.md`).

- The compiler copies a function out at every place that calls it. The street's exact mirror called the whole `field` at seven places (1.35 million characters): 10.2 s; at one place in a loop 4.4 s. People and cars five times: 3.1, now 0.6 s.
- On a phone the mirror looks through the coarse field (`glance.wgsl`): 0.5 s, and 0.6 ms a frame for the light instead of 2.0. Beside the old picture one reflection at the kerb is brighter.
- A pass's program was made anew for each use and each size of the picture; now once a world.
- The uploads (more than a packet holds) lay between the programs and parted them into two lots, one after the other. They go first now.
- Image of 4bfa1262a, without the last point: 30 and 16 s slowed, 10 and 13 s not slowed.
- Image of ce11ae5ee with all of it, measured in turn with the old copy, 19:19 to 19:25, slowed: old 18.1 and 19.0 s, new 4.7 and 8.3 s. The old copy alone went from 18 to 67 s with what else ran on the PC, so only numbers taken in turn
  can be compared; the 59, 67, 30 and 16 above were not.
- What stays is `shade`, the street's materials: 3 s alone. Left out part by part (`scratch-05/bare/ablate.py`, load 70, noisy): most of it is
  `matter`, in it `front_of` (the house fronts), then `room` (the shops' insides); no single call to take out. Left so on the coordinator's word: the start is not worked on further.
- During the wait the opening picture stands, the street itself, with "One moment, the graphics card is making the street". It has no bar: the engine doesn't learn how far the compiler is.
- The reef's shelves had loose stones beside them: their length changed outwards from the wall as well as along it. Now only along it.
- Image of ce11ae5ee, all plays: `work/swarm/index/games.md`, tree-05z. On a phone's screen it takes 10 to 43 s from a world's last lantern to the next one's first, walking included (PC: 7 to 26): the next world is made only behind the gate.
- 21da05e2b, not built yet: shelves only where a wall stands beside them, a step farther in; over the crest they hung loose. To check with the next build: roaming the reef, and the crest in Dolly.

## The numbers follow the hand (25 December, from 21:50)

What nobody else could say of a walk through a landscape: take hold of a rock and pull, and the machine finds which number in the world's own source put it there, and
the whole world obeys it. In the canyon a column of the temple, 26 m away, is `const CLIFF = 134.0`; pulled nearer, the whole temple comes, to 128. In the street a house's front is `const LOT = 9.6`, a house's width.

- `laws.rs` lifts every number the field is worked out with out of the text (404 in the canyon, 479 in the street) into a table, so that another value needs no compiler. Natively five worlds have the same triangles as before
  to within 33 of some 40 million corners; the street has 0.7 % more, its flat walls lie on the grid and rounding decides; its picture is the same. Cost: 6.70 ms a frame in place of 6.56 in the canyon, one run each.
- A number that is an exponent of `pow` stays in the text: with a sine below nothing under it the ground was NaN (10 million corners too many, found by halving the table).
- `feel.wgsl` tries all numbers at the held place in 1 to 5 ms, and 256 values of the chosen one in 1 ms. Chosen is what moves the place evenly, moves the rest of the land no more than it (from agent 10's solver), and
  is not within a sine or a noise: a frequency lets the whole canyon slide past.
- A small world is made for each step, in seven parts and then the light's field, as many of them in a picture as the card is quick for: triangles of 32 cm beyond 28 m, of 16 within that and of 8 within 12.
  Meanwhile the picture is drawn from two thirds of the points each way, sharp again 0.4 s after the hand rests. Natively, 1600x900, five other programs on the card: middle 9 to 25 ms a picture, 95 of a hundred under 32 to 53, 7 to 25 steps in 100
  pictures; the reef 36 and 60. A phone's settings on this card: 10 to 17 and 16 to 28. When the hand opens, the full world is there after 1.3 to 6.2 s (phone's settings 0.4 to 0.7).
- It goes as far as the world holds: a step is bounded (15 %, or 0.6 m and a sixteenth of the distance), the pull is not (a fifth to eight times). The temple comes over one until one stands in its hall; the canyon's wall pushed away opens
  on the sky; the cave breaks open to daylight at 30 m; the minster's pillars close to a front of pipes; at 0.48 m a house the street's small world found no room and was missing, therefore a fifth.
- Down is nearer, up is away. A rock that faces one comes along the gaze, a wall seen from the side straight out of itself; before that, pulling at the canyon's wall moved it hardly at all.
- The crossing nearest to the present number could be the wall behind the column that is held (131 to 112 in one step): only the same side of the rock counts now.
- What one looks at says its number, asked without waiting (3 to 7 pictures). Before the first click that is where the mouse is.
- Two faults found by writing every number of all six worlds into its file and reading it again: a number that became 1.0 or 2.0 was no number to pull any more (it is written 1.00 now), and a changed constant had everything compiled again.
- The hand's program was compiled when the world stood (679 ms natively; in the browser that stops the pictures); now with the others, behind the opening picture.
- An indirect dispatch of more than 65535 groups is left out without a word: a level of the small world was missing.
- For a while the old full world was drawn during the pull while the number ran, seen only because the two small worlds were counted.

A visitor's play in Chrome, 1600x900, of the image of 012283474 (26 December, 03:38, load 91 to 96):

- The pull works: CLIFF 134.0 to 114.3 and written, then 124.3; Z took it back. A picture took 64 ms in the middle, 223 at most with nothing held, and 77 and 475 while pulling. But the world was still being made while nothing was held, so
  the two cannot be compared.
- Fault: for some 18 s after the opening the line on the screen spoke of lanterns and a press did nothing, since the hand waited for the whole world.
- Long pictures, by the source: once a second a picture was drawn alone and waited for; after letting go nothing was drawn until the new world's coarsest level stood; the first moving picture made all its textures.

Changed since (c4bce3836, 08f9a8b7f), not yet seen in a browser: the hint speaks of the pull from the first picture on; the hand is there with the world's coarsest level; a press before that is kept and answered (`src/wish.rs`); none of
the three waits is left; the plants are looked for a few milliseconds a picture. Natively (04:13, load 50) a pull asked for at the start was held after 67 ms with 1 % of the world made, and the 43 pictures until the new world stood were all drawn.

The next world made ready from the last lantern on (0db72b7a8), emulated phone slowed four times, gate to walking: 13.5, 7.5, 13.0, 7.8 s; with a chain for each program's requests 8.7, 10.4, 16.9, 13.7; the copy before it, with chains, 8.8, 10.3, 14.1,
18.2 (21:47 to 22:01, load 60 to 83). The target of 5 s is not reached, and no gain is shown.

26 December, morning. Copies `tree-05zc` (fourth image, linked, port 9451), `tree-05zd` (fifth, port 9452), `tree-05ze` (sixth, not served). From the seventh on the branch is `swarm/engine-unlock`: round/unlock whole, with `demos/gorge`, this
task, one line of `demos/README.md`, and two files of `demos/craft/platform/wgpu` from here: a buffer's handle for another program (`dolly_surface`) and the card's time stamps. Zenity, GridCraft, PhotoCraft, WordCraft and DeckCraft are built from those too.

- Ten pulls in the sixth copy, quick and slow: 7 of 10 moved their number the hand's way. A quick push away brought the rock nearer; with the mouse refused by the browser only the first of two pulls did anything.
- The quick push: which way to go was read from rock or air at the hand's point, and a quick hand is behind the cliff's face at once, in the hall of the temple. Natively, 36 pulls each slowly and at once: 7 at once went the other way; with
  only that side of the number allowed 2, and others stopped a fifth of the way. Now the hand's way out of the rock and the metres one unit moves say which number is meant, and a face found near it corrects it (`Hold::pull`).
- The refused mouse: the program went on asking for it, and while it asks the page passes no press on (`needs/05-a-refused-mouse-swallows-every-later-press.md`). It stops asking after 0.6 s now.
- The black pool four seconds in: each new size of the picture began without the one before, which still water mirrors. The last two are handed over.
- Where a picture's time goes, sixth copy, all pixels of 1600x900 in a small window, load 58 to 76 (07:50): standing 17.7 ms in the middle, walking 26.3. Of the walk's, 17.1 are the graphics Worker standing still until the card answers a
  question the program put (44 of 56 in the slowest tenth); drawing takes the card 3.8. Writing buffers, compiling and the page's frames are under 1 ms each. The new Worker waits only when the answer is read, and the program reads it four pictures later.
- The same on the phone's size, load 49 to 73 (08:05), a real pull (rock made anew in 457 of 498 pictures): in the slowest tenth of its pictures, 90 ms each, 60 are that waiting. Making and drawing take the card 4.0 ms a picture, walking without a pull 3.3.
  What a pull makes anew is not what slows it.
- The question is a MAP_READ. It is put about once a picture in a walk (a new place is looked for) and read four pictures later: at most three are on their way, so the answer is there by then.
- The play on 1600x900 says nothing of what a pull costs: its pulls ended against the rock, and in 12 pictures of 689 was any rock made anew. The figures of the sixth in the large window (15 ms of the card a picture for the small world's mesh) stand beside it.
- 09:15: the work stops here on order. The seventh was never built: it waited for room (18 GB) and was taken out of the line. Its mends are seen natively only (36 pulls, slow and at once, none the wrong way), in no browser. The sixth is the last copy that ran.
  Left: the build, then ten pulls, the picture times beside the sixth's, a cold start with an empty store, the finger, the worlds' test.

## 26 December, evening: only the worlds and the walk

The owner reviewed it: no code on the picture, nothing to click and change, no lanterns; walking was buggy; show the graphics and the motion. Branch `swarm/gorge-plain`.

- Why one stuck: the field was taken for a distance. In the open it is only 0.1 to 0.2 round whatever has a cheap bound, and one wanted 0.32, so nothing visible stopped one (0.0 m/s for up to 12 s in the canyon at z 91 in Chrome, 7 s in Firefox). And
  one slid along x or z only. Now what is solid is looked for round the body, and one slides along its slope.
- `gorge walks`: 100 random walks in each world at 144, 60, 25 and 6 pictures a second; through each gate; none in the rock, none caught, and whoever stands in a corner is out in half a second when he turns away. 0 wrong in all six (19:34).
- Taken out: `hold.rs`, `laws.rs`, `wish.rs`, `door.rs`, `feel.wgsl`, the lanterns, the tour, the things interface, `~/gorge`, the street's sunrise.
- New to see: the minster's rays have the colour of their glass; the street's rain goes harder and softer.
- The owner played it and wants it to walk by itself from the start (21:18). `src/guide.rs`: along the middle of the way, round what stands in it, through the gates; a key, a click or a finger takes over from where one is, 20 s after the last key, or at once when the mouse is let go, it goes on. Space stops and starts it.
- Who walks by himself showed what no walk by keys had: on a busy PC (load 30 to 60) he stood up to 6 s before a shut gate. One late picture, whatever made it late, halved the pace the next world was made at, and it came back by a block a picture.
  Now the rest of the work is spread evenly over the way still to go; who only looks at a gate hurries nothing. In Chrome then twice 230 s by itself: the longest stand read was 0.44 s (22:12; the street's and the reef's lines were not read) and 0.10 s (22:18, all six worlds, with room on the card for one world at a time).
- 23:00: the owner wants it to begin in the street. It does; the canyon's opening pictures are deleted.
- The first 3 s in the canyon had some ten pictures of 100 to 200 ms: the world's steps grew until several pictures were late at once. They now grow by an eighth, and halve and keep a ceiling after a late one, which rises again slowly.
- Left: one wait in most gates. In all three starts timed in Chrome it fell into the 0.3 s in which the helper process (`src/ahead.rs`) waits for the next world's last programs: it hands the compiler one every 20 ms and the large ones (`shade`, `reflect_`) end together.
  Untried: the helper waits for each before the next (`device.poll` in `waits_its_turn`). It was built but never measured, and is left out.
  Longest wait through the gate in three runs of 9103a087b, on a card others used too: street 225, 400, 400 ms; snow 267, 138, 34; canyon 105, 100, 52. The aim was 50.
- Open: in the test (Chrome in a window on a display of its own) about one picture a second takes over 50 ms, all the way through every world (23:21, load falling, clean build). In Chrome without a window it is not there: 240 s through all six worlds, 7 of 14,335 pictures over 50 ms, 5 of them after the first two.
  It is neither the once-a-second measuring nor the test's record: without a window both ran and it was absent. The cause is not known, and a visitor's Chrome has a window.
- Checked on the clean build (6c5932ad0): that walk from the page's own start, and the test's `itself city`. The first picture comes 0.46 to 0.66 s after the page's start, the canyon's came after 0.51 to 0.72 (three each); the street is whole after 3.6 to 4.1 s, the canyon was after 2.8 to 3.5.
