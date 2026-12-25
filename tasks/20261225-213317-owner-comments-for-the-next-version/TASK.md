# The owner's comments for the next version

- STATUS: OPEN
- PRIORITY: 310
- TAGS: release,demos,cher,landing,packages

## The owner's words, 25 December 2026, about 21:33

> This looks good, some comments. 1: I want drag and drop of a file to trigger the upload host module. 2: pi GPUI the + project button doesn't work, directory doesn't exist error or something. 3: The landing page is great. I want the deep hedger as well. 4: The demos on the landing page are good, but they all need heavy polish. I want the "a house of windows over the sea" to have kind of the same stuff as the landing page, more rooms, add amy, and remove classicube and the stupid jumping jack thing. I want this to be a more resource intensive "os" that is actually useable in a user friendly way (text editor, package management, file viewer etc). All landing page demos are ok but ALL need heavy polish. Feel free to rework core concepts. Every byte of the computer is a cool concept but needs a rework to be cooler. The donna logo looks like shit fix it, same concept but make it look nice. Rework cyndi completely visually, make it look nice. Add one modern text editor with nice look and feel that suits the environment with like syntax highlighting, buttons etc. Zed? I don't really know but it should fit, and it should exist in the workspace. Add pi-durable and pi-roam as packages. Also, the local models that much work has been put into should get a showcase demo from the landing page/demos. Also, I want you to add one demo that is a visually striking very simple mobile/PC playable game that uses godot engine and really cool models from blender and add it as a demo. Also, for the next release, I feel there are demo videos that havent gotten uploaded and like stuff that you missed, so for next release I want to update that. Also, in cher and other stuff it should be something that highlights all the libraries/cli tools etc that can be installed (not only the apps). Continue with the same amount of agents and work through the night given this feedback.

About 21:35:

> Also, the save session screen styling is garbage, it's like blakc text on dark background. Fix it. Make it dolly like with the yellow theme.

On 06's first idea for the game (a lighthouse whose beam one steers from one place):

> I saw your game idea, I don't like it, I don't want it to be static you should be able to walk around and explore.

On the demos, later the same evening:

> And when I say you have to improve the current demos I mean you need to create somthing REVOLUTIONARY. All of these are just scratching the surface.

So "polish" is not the measure. For each demo: what can be done here that could not be done in any browser, game or operating system before, and does the visitor meet it within the first minute?

## Who does what

| | What | Who |
| --- | --- | --- |
| 1 | A file dropped on Dolly goes through `upload@0` | 08, R3 reads |
| 2 | Pi GPUI: the + project button fails (directory does not exist) | 02 |
| 3 | The deep hedger on the landing page | dh, R1 |
| 4 | The house over the sea becomes a usable system: the landing page's things, more rooms, amy, text editor, packages, file viewer; ClassiCube and the jumping jack go | 01 |
| 5 | Every demo on the landing page heavily polished, concepts may change | each demo's agent |
| 6 | Every byte of this computer: a new, stronger concept | 07 |
| 7 | Donna's logo drawn anew, same concept | 04 |
| 8 | cyndi's look made anew | 04 |
| 9 | A modern text editor (highlighting, buttons), also in the workspace | 10 |
| 10 | pi-durable (`@earendil-works/pi-durable`) and pi-roam (`pi-roam`, w-winter) as packages | 02 |
| 11 | A showcase of the local models, reached from the landing page | 03 |
| 12 | A simple, striking game for phone and PC: Godot, models made in Blender; one walks around and explores | 06 |
| 13 | Demo films that were made and never uploaded, and what else was missed: ready for the release | 09 |
| 14 | cher and the others show the libraries and command-line tools that can be installed, not only the apps | dh |
| 15 | The save dialog (`host/snapshot/ui.mjs`) in Dolly's yellow look; its text takes the page's colour (`color: inherit`), which is black where the page sets none | 08 |

## Decided

- The demos on the landing page stay; the question which ones is answered. They are reworked before they are built on the round's images again.
- pi-roam: two packages carry the name on npm. `pi-roam` hands a running Pi session to tmux; `pi-roam-code` is a code index. The exact name is taken.
- Dropping a file is the user's own choice of that file, as in the picker: no new authority for the page's guest.
- Films are made ready; nothing is uploaded before the owner's word for the release.

Done when each row plays in Chrome and Firefox, the demos also in a phone's size, and the owner has seen them on http://127.0.0.1:9100.

## Row 12, The Sleepers: where it stands (26 December, 04:14)

- One walks an island; a hill is a sleeping giant. One wakes it, presses B, pulls its head in Blender, presses "Wake it", and the giant stands there with the new shape. Played whole on copy 4 on this PC; branch `swarm/sleepers`, fec98ba81.
- From B until Blender can be used: 99 s and 123 s at a load of 70 to 80; for about 75 s of the 99 there is only a still picture. "Wake it": 38 s and 30 s. Copy 5 (not built) lets one walk while Blender is fetched and translated, and bakes only the changed part.
- A pull made before the brush is Grab does nothing; copy 5 asks for the pull only then. The flowers on the head are buried by the pull; asked for.
- Showing Blender with its first picture needs a new Blender build: 20261226-025743, next version.
- Not played yet: the phone's shape.
