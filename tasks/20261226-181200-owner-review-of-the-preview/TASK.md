# The owner's review of the preview: eight demos stay, each made simpler

- STATUS: OPEN
- PRIORITY: 100
- TAGS: owner,release,landing,demos

## The owner, 26 December 2026, about 18:12, verbatim

"I found neovim slow when it was running through cher so I thought maybe something wasn't right in that whitney rendered version (that also shows the bar at the top). Some feedback on http://127.0.0.1:9600 ~ 1: Dominoes: remove the command stuff.. it's just noise. The dominoes are cool. I want to be able to move around easily with wasd and right click, then left click to place stuff. Focus on that, remove the other stuff. 2: Six worlds: Same here... remove the code "click to do whatever", just focus on showing off the graphics and motion. Walking is kind of buggy make that work instead of adding these weird things, also remove the lantern things, noone cares about that. 3: grass wind thing, same here I like the graphics but the movement sucks, it should take the cursor to be able too look around, then like left click for wind or whatever, keep it simple. 4: "a creature of clay" I like the concept but still feels half baked so I want to put it aside and not include it in the release. 5: The "A house of windows" is great. This should be at the top of the landing page. When I'm trying it now I get a lot of errors like " "xxxx did not come: press its picture to try again" all of those errors should be fixed. 6: A city that rises is AWESOME. Sometimes scroll to zoom in/out doesn't work. 7: Twenty lines of C - perfect. Simple. 8: A city of it's own code. I love it, but I want it simpler. Too many buttons for random stuff. 9: The every byte stuff is awesome but the terminal is too buggy. 10: Drop the bell thing (or just pause it, the history will be in git). 11: The new donna logo is awful, even worse than the previous one. 12: Remove the deep hedger from the release demos but keep it locally. 13: I want the start thing to be above the demos on the landing page. 14: I want one demo that highlights running local modules through llama, so users can try them (some qwen by default, with options to load larger ones). I think.. for now.. keep: six worlds, dominoes, a house of windows, a city that rises, a rowl 20 lines of C, city built of code, every byte of this computer. Drop the other ones from the landing page and this release. Also, what text editor did you add and where can I see it?"

## What it means

- The landing page: Start above the demos; the house first among the demos.
- Demos of this release: a house of windows, six worlds, dominoes, a city that rises, twenty lines of C, a city of its own code, every byte,
  and a new one for local models (llama, a Qwen by default, larger ones to choose).
- Out of the landing page and this release, kept in git: the field in the wind, the creature, The Sleepers, Say what to draw, the lantern, the
  office you can break, the bell, the deep hedger (stays on this PC). Only demos go; no program, package or toolchain does.
- Neovim: cher's own drawing, on the owner's kind of computer, compared with the same Neovim in Dolly's plain terminal.

## State, 26 December, evening

- Landing page: done on swarm/landing-review b1d2a0519 and in the preview (Start above the demos, the house first, seven demos, a tile for the
  editor mariah, a plain Donna logo: a square in a square). The card for local models comes with its demo.
- "xxxx did not come" in the house: the preview's copy held old builds of its packages, which the installer refuses. GridCraft, WordCraft,
  DeckCraft and the film are in now; Ladybird and PhotoCraft are still being built. To prove: every picture in the house opens.
- A city that rises: over the code panel the wheel did nothing while the code fitted into it. Mended in rise.c, not built yet.
- Given out: dominoes to 09, six worlds to 05, local models to 03, the city of its own code to 10 (after Pi GPUI's scrolling).
  Next, as soon as one of the five has ended: every byte's terminal (07), Neovim in cher against the plain terminal (01).
- Cut on the way: gravity loses its code panel, so nobody can type a change of their own into the engine any more.

## The owner, 26 December, 18:21

"I wan the local demo showcase to be able to try different models"

So the models are the centre of that page: in sight from the start, of different makers, one press to get one and one to switch, the same question
put to another one, each answer with its model's name and speed. Agent 03 has it.

## The owner, 26 December, 18:33

"I feel like there was work before to update and use some later better local models and newer llama not sure thats on main?"
"I want the latest and greatest in the local LLM demo page"

- The newer models (10 December: Gemma 4 12B, Ministral 3 8B, LFM3, Qwen3.5-9B, Qwen3.8-27B) and llama.cpp 1.1.1 are on main and in the release.
- llama.cpp 1.2.0 is not: one commit on swarm/agents-llama-1.2 (8e39fcd04, 22 December), type-checked only, never built for Dolly.
- Decided: the page ships the newest llama that passes here, and the newest models that work with it. Agent 03 has the engine; the models are being looked up.

Looked up on 26 December (vendors' pages on Hugging Face): no small Qwen4 exists, only Qwen4-35B-A3B, smallest file 21.3 GB, too large for a tab.
New for us are Granite 4.2 3B (IBM, 25 August, Apache 2.0, 2.24 GB) and MiniCPM5-15B-A2.5B (OpenBMB, December, Apache 2.0). Neither has run in Dolly.
Waiting for the owner's yes, as large downloads on this PC are off: llama.cpp 1.2.0's source (about 40 MB) with its Dawn headers; Granite (2.24 GB) to try it.

18:50: in the house every picture but PhotoCraft (being built) opens in Chrome; Firefox comes with PhotoCraft. Found on the way, given to agent 01
with Neovim in cher against the plain terminal: the search finds `system-monitor` only as a library and Enter opens a shell; WordCraft starts with
"Get the Missing Fonts" over the page. First dominoes at 9548 and the models page at 9612 are with the owner to try.

Evening, by R4: every picture in the house opens in Chrome and in Firefox, each looked at. In Firefox the word `city` finds the snow globe; tried again with
the new search. Dominoes merged (7c9f0a428), its test 10 of 10 in Chrome. Agent 07 has begun with every byte's terminal.

Every byte's terminal, found by agent 07 in Chrome on 26 December, being mended in demos/every-byte: 1. a command longer than its row leaves copies when
edited; 2. no scrolling back; 3. no selecting or copying; 4. Ctrl+D or exit ends the demo; 5. reversed and coloured text unreadable; 6. the cursor
vanishes while typing; 7. flying words cover the text; 8. a tap on a phone brings no keyboard. The first is Slop's (redraw_line clears one row, so
/default/ has it too): core, for the next version.
City of its own code 9615 and the models page 9618 are with the owner; both merged (c0601211e, 489d597b2). "Twenty lines of C" stays as it is.

20:10: Lean ends between 22:20 and about 01:05 (lean-std took 2.25 times its record on the busy PC). cher, Pi GPUI, the workspace and the landing
page are built beside it, not after it. The tap for the keyboard (8) needs the page: next version, 20261226-201100.

20:35: the preview on 9600 has the new house (search, WordCraft's fonts), cher, workspace with the mended Pi GPUI, rise (the wheel zooms over the code too)
and the simple city; page of 002b33779, looked at in PC and phone size. Opened in Chrome here; the tests of cher, the landing image and the workspace are
still to run. The models page (9618) follows when its two model packages are built. Six worlds: the half-second stop before each gate is the next world being
made; a second process does it now, being built (9454). The disk fell to 16.1 GB at 20:27 and the builds paused for two minutes; 31 GB after clearing.

20:49: the models page stands on the landing page of 9600 as the third demo, with the release's images and the models from this PC's disk (nothing goes to
Hugging Face from the preview). Its test is green in Chrome and Firefox; Qwen3.5-2B answered from the card, its window and a fresh store in Chrome,
14 tokens a second on the loaded PC. lean-meta 310 of 1,252 modules at 20:42: Lean between about 22:45 and 23:20.

21:02: Every byte's mended terminal is with the owner at 9552 (nine checks green in Chrome and Firefox; an older test of the demo fails now and then, being
explained). Six worlds at 9454 with the owner: one click takes the mouse, W walks through the gates. Longest wait at a gate in Chrome, one run each, old
against new: before it 485/350/383 -> 37/34/134 ms (street, snow, canyon), on the way through 70/32/39 -> 347/200/30: a new stop, being mended.
All images but Lean and Codex are built; cher, workspace, Pi GPUI, landing image, house, gravity and chat are green in both browsers.

## The owner's second look, 26 December, 21:15 to 21:18 (verbatim)

- "On http://127.0.0.1:9552/every-byte I can't zoom in enough to see every byte anymore..." The redesign of this morning (2945c8dfa) clamps the wheel to
  0.3 to 1.15 of the first distance; the version before zoomed freely about the pointer. With agent 07: the zoom down to readable, true bytes comes back.
- "I just tried http://127.0.0.1:9454/gorge, it's okay now, but I want the autopilot autowalk to be on by default." With agent 05: walks by itself from the
  start, a key, click or finger takes over, goes on by itself after a while. The stops before the gates are being mended first (9474).
- (about 21:28) "http://127.0.0.1:9600/rise/ I like it, but I don't get the break it open it touch it etc. I like that the editor opens, and git/lua looks super
  cool but theres so many buttons that dont work.. When I load the page the city is already built and rebuild is not rebuilding it unless I like switch to
  another project. git/lua are awesome, I want to add some more examples. Basically short story is, remove buttons, polish the core, add more example
  projects." With agent 02 on `swarm/rise-plain`: Git rises on load, the projects and one Rebuild are the only buttons, a click opens a house's source, three
  to five more programs from the sources already on this PC.
- (about 21:33) "The local AI demo is completely off point. I want to run them in pi in a terminal that has skills to know about the environment they run in, and
  also the context size should be tuned enough to be useful (and changeable). Basically, do not add a new custom agent.. reuse what already exists." Then, to
  what `pi-local` is: "Yes, I want exactly that, but more user friendly (someone who doesn't know anything about dolly should be able to try)." So `demos/chat`
  leaves the release and the card opens Pi with `/local`. With agent 03 on `swarm/local-pi`: a plain first choice of a model, short skills, a context derived
  from the card and changeable.
- (about 21:35) "Pi coding agent from the landing page should be ONE bare bones terminal, not run inside the windo manager system"; then "Also, remove pi-desktop
  from the landing page." On `swarm/landing-pi`: Pi's tile opens `/pi-agent/`, Pi Desktop's tile is gone (its image stays in the release).
- (about 21:40) "Also... why did you create mariah?....... I wanted to PORT a nice visual text editor absolutely not create a new one. There are ENOUGH text
  editors in the world. I just want one to be available that is a good fit for dolly and that has a GUI. I was thinking Zed?" My misreading of 25 December's
  "one modern text editor". mariah leaves the release (`swarm/no-mariah`, code stays in git); Geany, ported earlier, takes its places. Zed: own task below.
- (about 21:45) "Also, "a city of it's own code".. it should not TAKE over the mouse, now I can't click on anything. I jsut want to be able to control the camera
  by holding right click. Also, gravity is not interesting, the cannon that shot a ball was better. Do something like that but a bit more inventive, it should
  still be extremely simple." With agent 10 on `swarm/city-cannon`.
- (about 21:49) "Geany is nice but it's too simple. I want something like zed as well. Keep geany as is. Yes codex should open in a terminal. Nothing should pull in
  those extra stuff unless it needs it. I feel you threw everything into cher, I do NOT want that, cher/workspace stuff and some demos really need it but other
  stuff should be as simple and small as possible." **Rule: a program or demo carries only what it needs; cher only where windows are the point.** 28 tiles of the
  landing ran in cher. With agent 01 on `swarm/plain-programs`: one small image that runs the named program alone; rise and Every byte are looked at too.
- (21:52) "Yes download it upgrading llama is high prio." llama.cpp 1.2.0 (41 MB) and its Dawn headers are in `.cache` since 21:53. With agent 03 on
  `swarm/local-pi`: built first, every offered model tried again on it, 1.1.1 only if one gets worse.
- (about 21:57, answers to nine questions) "1. yes 2. yes. 3. no just wait for next release. 4. no 5. if you couldn't find anything forget this for now. 6. yes 7. YES IVE
  TOLD THIS MULTIPLE TIMES. ITS THE DESIGN OF THIS SYSTEM 8. yes 9. no". That is:
  1. The five new npm tools are published with this release. 2. The npm name `dolly-build` is registered; the owner approves it at npm's login.
  3. The README's npm lines are not pushed early; they go with this release. 4. RTS Arena and ClassiCube's agent stay out.
  5. Neovim in cher: no more questions; closed unless something is found. 6. The 61 leftover build containers go.
  7. **When the kernel changes, every image rebuilds. Permanent; never asked again.** 8. The OpenRouter key may be used for the paper desk's test, at most $1.
  9. Granite is not downloaded.
- (22:06) "yeah add both to the landing page under agents. Also remove pi desktop from the landing page (not sure if I said that already or not)". Both: pi-roam and
  pi-durable, two tiles with agent 01 on `swarm/plain-programs`. Pi Desktop's tile is out of `round/unlock` and of the preview since 22:05.
- (22:01) "yes delete the 38 unnamed images": Podman's, deleted at once.
- (about 22:25, on the rising city's first new version, 9701) "The new rise program - better, but the scroll doesnt work (drag drop on the scrollbar is off), also
  the window seems a bit musplaced/cut off, have some better taste here. Also, I want to keep the "try it" button after something has finished." With agent 02 on
  `swarm/rise-plain`: a scrollbar that can be dragged, the source panel with even gaps and the city beside it, "Try it" runs what was just built.
- (22:27) "Remove slopshare.dev from startpage and favorites in all versions of ladybird. Keep the other ones. ladybird.org should always be the startpage."
  On `swarm/ladybird-start`: the page's own, cher's and the house's, the X11 desktop's. Eight favourites are left. Source tests 574 of 574; images and
  browser tests with R4.
- (22:30) "Yes remove from netsurf as well, but low prio." NetSurf's first page in cher, its built-in home page and the Windows one's. Not started.
- (22:31) "Whats the eta for a new iteration of the landing page?" → 9600 switched at 22:37: programs start without cher (page `program`), pi-roam and
  pi-durable, rise 9701, gorge 9477, every-byte 9554, code city 9625. Still through cher: Pi GPUI, Padu, Donna, adele, Blender, GPicView.
  GPicView alone on the page ends with "null function", four times of four; in cher it opens.
- (22:47) "In cher dekstop. The hjlk keybindings are reversed. Also, the top bar "text" is weird, in the beginning it shows ladybird/imgui, but after a while of moving that text disappears and it's just 1 2 3. Also drop the imgui demo from default at workspace 3. And have ladybird installed from the start, I don't want it to start loading after a while."
- (22:49) "pi roam is completely wrong... you installed some random extension, I want the pi product GUI thing they recently released... drop this pi roam extension completely. Also launching pi durable is terrible, I don't really know whats different the demo doesn't tell me? It just seems to start normal pi?"
- (22:54) "Also, X11 is showing twice now on the landing page." The small tile goes, the card under Start stays. On 9600 since 22:54; the branch with 01.
- 22:58, found by 02: on 9701 (and 9600 since 22:37) every real build in rise fails to start: make is begun in a process group of its own, which the libc refuses with ENOTSUP. Rebuild stays at "make begins", a save compiles nothing; what rises is the record. The coordinator had told the owner that Rebuild works: wrong. Fix building.
- (22:59) "Also. The house of windows demos needs updates, the christmas thing and sweep are no longer in scope so replace them with something else."
- (22:59) "Also I want the gorge thing to start in the city world (tokyo)". With 05, in its clean build of tonight.

## 27 December, 00:00

> A city of it's own code... click to shoot makes it so I can't click the code anymore......... make it shoot on space or something

- A click opens the code of the wall (or of the line in the street) that is pointed at; Space shoots there, held longer a larger ball. On a phone a tap
  reads and a held finger shoots. The cannon (602569f88) had taken the click from the code.
