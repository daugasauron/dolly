# games: demos/{godot,xonotic,zero-ad,rts,slopyard,classicube,blender,fingers}

Written without a browser: `node --check` on every file, and the Node tests of rts, classicube and zero-ad.
"After" seconds are estimates from the round's per-case log and the waits removed, not measurements.
GPU stage files are marked (gpu).

| file | s before | claim | verdict | what changed | s expected |
|---|---|---|---|---|---|
| godot/godot-flyover (gpu, ran last and alone) | 373 | the front page starts Voxel Flyover; keys, mouse and capture fly it; it draws on gpu@0 | FASTER, takes in touch | Gone: the frame-pacing counts (they needed the GPU to themselves), the 30 s flight (now 10 s) and Chrome's chain, moon and tour flights (35 + 80 + 100 s: the game's own scripted logic). Mouse, L, D/W and climb-look unchanged. One finger-only flight in Chrome added. No longer needs `quiet` | 140 |
| godot/godot-flyover-touch (gpu, busy) | 140 | fingers fly it | MERGE into godot-flyover | six page boots became one flight in a page already open, Chrome only (touch@0 in Firefox is test/touch-browser.mjs's). The ring that gives the board back is in it. Gone: the phone held upright, and the climb looked at with a finger (the mouse does it) | 0 |
| godot/godot-gpu (gpu) | 317 | RenderingDevice on gpu@0: Mobile, Forward+, effects, the editor, the Project Manager; three games start | FASTER | five editor/scene starts became one: Project Manager, editor, and the game the editor runs, all on one project that has the 2D checks too. The editor's plugin starts the game and quits at a K, so the F5 and Ctrl+Q loops (rounds 10i, 16d, 16e, 21) are gone. 120 frames, not 300; Drift 10 s, Airtime 12 s | 160 |
| godot/godot-editor | 110 | import, export, Dodge the Creeps, the editor's window in software, the double click across slow frames | FASTER | Chrome only | 52 |
| godot/godot-browser | 18 | Godot headless and on Mesa: canvas, sound, key, click | KEEP | frame rate gone; waits for the tone, not for 30 frames | 17 |
| xonotic/xonotic (gpu) | 346 | the client draws the menu and a match on gpu@0, takes input, survives SIGKILL | FASTER | Gone: two one-minute server benchmarks, the timedemo, separate runs for the ultimate preset and boil, the 40 s kill run. One match does it: ultimate preset on space-elevator, boil at F9, SIGKILL. Menu 23 s, not 33. Firefox on gpu@0 added (the match alone), as desktop-xonotic is gone | 170 |
| xonotic/xonotic (suites) | 213 | the software fallback; gmqcc's progs.dat on the dedicated server | FASTER | Firefox only (Chrome is the GPU run). The dedicated server moved here from the GPU stage: 15 s with 4 bots | 110 |
| xonotic/amy | 14 | libogg, libvorbis install alone | KEEP | | 14 |
| zero-ad/0ad-multiplayer | 282 | two engines stay in step over ENet and the relay | FASTER | Firefox only; 40 turns, not a battle to its end (149 turns at 0.8 s). The visual modes, which no run used, are gone. The last round's two replays pass its comparison: 40 hashes, identical | 55 |
| zero-ad/0ad-graphics (gpu) | 87 | the game draws, sounds and takes input on gpu@0 | FASTER, takes in menu | Chrome and the installed Firefox (which only desktop-zero-ad had). Gone: the 40 s economy, frame timings, skinning and texture toggles, the software/no-BC/core-limits/CPU variants that no run used | 90 |
| zero-ad/0ad-menu (gpu) | 63 | settings are saved and reach the sampler; a skirmish starts from the menu | MERGE into 0ad-graphics | same boot. Gone: saving and loading through the menu (the engine test loads a save in a fresh engine) and the random map | 0 |
| zero-ad/0ad-engine | 74 | determinism, save/load, the control protocol, Petra | FASTER | Chrome only | 37 |
| zero-ad/0ad-enet | 15 | ENet over the relay | REMOVE | multiplayer uses it for real; the relay's refusals are 0ad-relay.test.mjs; linking is amy-cases | 0 |
| zero-ad/0ad-openal | 5 | OpenAL mixes | REMOVE | amy-cases (samples), 0ad-graphics (sound at the page) | 0 |
| zero-ad/0ad-spidermonkey | 6 | SpiderMonkey runs | REMOVE | every engine run is it | 0 |
| zero-ad/0ad-large-match (on demand) | - | measures long frames for 30 minutes | REMOVE | a measurement, not a test | 0 |
| zero-ad/0ad-shaders | 10 | every translated shader links; skinning and border sampling are exact | KEEP | the only check of all permutations | 10 |
| zero-ad/amy, 0ad-relay.test | 24 | five libraries install alone; the relay's limits | KEEP | | 24 |
| zero-ad/recipes.test | - | restates the recipe | REMOVE | (another agent had already staged it) | 0 |
| rts/rts-browser | 595 | the arena: launcher, two synchronised engines, replays, Pi players | FASTER | Chrome only. Gone: both replays watched at normal speed (the fast ones to EOF stay, now for both players), a second Pi match, the second pass over pickers and prompts that rts-launcher.test.mjs has, the paid live mode and rts-live.mjs. Lifecycle keys watched 0.5 s each, not 1; the release-order race 5 times, not 20 | 150 |
| rts/rts-export.test | <1 | the live mode's exporter | REMOVE | tested only rts-live.mjs, which is gone | 0 |
| rts/*.test.mjs (3) | <1 | units | KEEP | | <1 |
| slopyard/slopyard (gpu) | 120 | the car drives from the keyboard; its program is edited and restored | FASTER | the 17 C programs (92 s, no GPU in them) are out | 28 |
| slopyard/slopyard-world (new, suites) | - | the world's physics and saves; the Lua programs' limits | new | keeps slopyard-mechanics.c and slopyard-controllers.c; the other 15 (strategies of catalog programs) are removed | 25 |
| slopyard/amy, gamedev.artifacts | 30 | raylib, box3d, lua5.5 install alone; no SDK build trees | KEEP | | 30 |
| blender/blender | 54 | Python, Cycles, glTF, add-ons | FASTER | Chrome only | 28 |
| blender/blender-gpu (gpu) | 63 | the window on gpu@0 in both browsers, text, a key | FASTER | redraw timings and the kept screenshot gone | 55 |
| fingers/fingers | 4 | SDL2's finger events | KEEP | | 4 |
| classicube/amy, *.test.mjs | 5 | installs alone; room and agent units | KEEP | removed four fixtures (795 lines) that nothing imports | 5 |

Totals: GPU stage 1509 s to about 645; suites 1459 s to about 560. All: 2968 to about 1205.

## For the coordinator: lists to change
- `demos/run-browser-tests.mjs`
  - `display`: remove godot-flyover-touch and 0ad-menu. 0ad-graphics and xonotic: `both`.
  - `busy`: remove godot-flyover-touch. `quiet`: now empty, so remove it, its comment and the `alone` it feeds.
  - `onDemand`: remove 0ad-large-match.
  - `longest`: rts and xonotic lower, 0ad-multiplayer out. `longestDisplay`: godot-flyover, godot-gpu and xonotic lower.
  - `withoutDisplayToo` keeps xonotic.
- Recipe that names tests: demos/zero-ad/Dollyfile-zero-ad-deps:55-62 builds enet-check, openal-check and
  spidermonkey-check for the three removed tests. Their sources (test/fixtures/0ad-{enet.c,openal.cpp,spidermonkey.cpp})
  stay because demos/zero-ad/prepare-sources.sh:6,82-84 stages them. Drop all of it at the next round that rebuilds zero-ad.
- test/fixtures/gpu-core-limits.mjs has no user now.
- READMEs edited: godot, xonotic, zero-ad, slopyard, blender.

## To run (none of these has run)
    node demos/run-browser-tests.mjs rts zero-ad xonotic godot slopyard blender
    node demos/run-browser-tests.mjs --display=:N --lock=FILE godot xonotic zero-ad slopyard blender
    node --test demos/rts/test/*.test.mjs demos/classicube/test/*.test.mjs demos/zero-ad/test/*.test.mjs
then each changed file 10x alone, and godot-flyover 10x beside other GPU tests, before it leaves `quiet`.

## Unsure
- New thresholds that no run has confirmed: Drift >= 2 rings and > 5000 warm pixels at 10 s; Airtime pad >= 4 at 12 s;
  the scenes' colours at frame 120 (they were measured at 300); boil's screenshot lit > 0.2; the flyover's frame at 10 s.
  Correct a threshold from what the run prints, do not just loosen it.
- godot-gpu: the editor's plugin calls EditorInterface.play_main_scene(). F5 and Ctrl+Q themselves are no longer pressed.
- 0ad-graphics takes a compute dispatch as "the match shows its units"; it has not been seen for the skirmish, nor the
  menu's coordinates in Firefox.
- xonotic: the match now runs as a background job of the shell so that it can be killed; the F9 bind holds two commands.
- godot-flyover holds keys for fixed seconds; a starved GPU once turned the board less than expected. W is now the only
  one near a limit, and it is held some 9 s.
- No longer proved: upright phone layout of the flyover; its moon, chain and tour; even frames; 0 A.D.'s menu save/load,
  random maps, UI training and building; Slopyard's strategy programs; Seven Kingdoms, 0 A.D. engine control, Blender's
  Python and Godot's software editor in Firefox. No test plays the ClassiCube agent world (none did before).
