# The owner's comments on the demos, and the release they make

- STATUS: OPEN
- PRIORITY: 350
- TAGS: release,demos,landing

## The owner's words, 26 December 2026, about 09:11

> Feedback: The window thing, it seems it opens new windows when I click, scroll/zoom isn't easy to understand how it works, and the windows like open new ones that are hidden behind ones that exist? when i close one theres a duplicate behind it? not sure how to understand. Otherwise it's goood. "every byte of this computer" - I don't like the fish thing the other stuff is ok. The gravity/thow universes - I don't understand anything doesn't seem interesting. For "the sleepers" make it just a game, remove the blender part. I like the walking around and graphics, make it cooler. and more interesting. More shaders more stuff. "Share a creature and let it run" I like the idea but now its slow and sluggish and buggy, it feel half baked. New cyndi is perfect. I like the lantern mojo thing, its simple, cool, and works. In cher - the workspace - I want the top bar to have a slightly different background color, it is a status bar but now the text blends in too much with whats around it. Maybe add a border. For deep hedger, I like the simplicity, but there needs to be numbers on the axis somehow, maybe only on hover or something. I want you to focus more on the office you can break. More stuff should be breakable, including the walls. Especially with the demolishion ball, that should break the walls. I don't like the forest thing, close call but I just don't like it. I still don't like "Dolly from the inside", bake it together with the "every byte of this computer" and make the graphics simpler? Similar to the git compile thing with some beams. Ok after now, I want you to only use 5 subagents, convert this message to tatr tasks, and work towards cutting a new release with all this feedback. I will only review the landing page, so everything needs to be in there. One more thing, on the landing page "Start", I want to add the old X11 desktop along the current 3 ones.

## State, 26 December 2026

- Five subagents at most from now on.
- The release is made of all this. The owner reviews the landing page and nothing else, so everything of the release is reached from there, the wishes of 25 December included (20261225-213317).
- Whether the release is published stays the owner's word.

| What | Task | First in charge |
| --- | --- | --- |
| The house over the sea: windows a newcomer understands | 20261226-091201-house-windows | 01 |
| Every byte and "Dolly from the inside" become one demo | 20261226-091202-computer-inside | 07 |
| Out of the release: the thrown universes, the forest, the machine | 20261226-091203-drop-demos | R4 |
| The Sleepers becomes just a game, without Blender | 20261226-091204-sleepers-game | 06 |
| Share a creature: smooth, and finished | 20261226-091205-creature-smooth | R5 |
| cyndi goes into the release as the owner saw it | 20261226-091206-cyndi-stays | R4 |
| The lantern in Mojo goes into the release | 20261226-091207-lantern | R4 |
| cher: a top bar that stands out | 20261226-091208-cher-bar | 01 |
| Deep hedger: numbers on the axes | 20261226-091209-hedger-axes | dh |
| The office you can break: everything breaks, the walls too | 20261226-091210-office-breaks | 09 |
| Landing page: the X11 desktop under Start | 20261226-091211-start-x11 | R4 |
| Links in Pi GPUI open in a new browser tab (added about 09:16) | 20261226-091630-links-open-outside | the coordinator, then 02 |

`pi-durable` and `pi-roam` (the owner asked for them on 25 December, and again on 26 December at about 09:18): finished and tested on `next/pi-packages`, first meant for the version after this one; they go into this release.

Not named by the owner and kept as decided before: the world made by 20 lines of C, the city built from the code that holds it up, the evening hall of dominoes, Git being compiled.

Five agents work at first: R4 (the release), 09 (the office), 01 (the house, cher), 06 (The Sleepers), 07 (Every byte with the machine). When one is done its place goes to the next: the creature, the hedger's axes, the local model's demo (`next-word`, the owner's wish of 25 December), Six worlds. The other agents hand over and stop.

## Done when

Every task above is closed, the landing page's packed site has passed, and the owner has its address.

Prebuilt files: every-byte's two Wasm files are built inside Dolly since 8d7b4f5bf (round/unlock); no .wasm file is left in git besides the seed. For after the release: Wine's TinyCC is listed as prebuilt; look whether Dolly can build it.

Asked for on 25 December: the text editor (mariah) is in round/unlock since 0690ce027 (to try: http://127.0.0.1:9535/editor/; open: slow starts in Firefox, the wheel in long files). The local models' demo is called Draw me (http://127.0.0.1:9609/draw-me/), branch swarm/next-word-round b88fa0354, built right after the catalog.


Also made elsewhere and taken as they are: demos/sleepers/shaders/*.webgpu.cache, Godot's own translations of the shaders, taken out of a session. After the release: let the recipe make them inside Dolly. Without them the first picture has a gap of about 5 s instead of 2 to 3.

## 26 December, 18:12: Codex is built after Lean

Codex took 18.5 GB at its peak last time and does not fit beside Lean. The catalog's run leaves it out; codex and codex-agent are built after
Lean, and the freeze stops if any image of the whole list is missing. Both stay in the release.
