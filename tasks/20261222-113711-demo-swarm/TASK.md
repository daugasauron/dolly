# Ten agents go through the applications and demos, on branches

- STATUS: CLOSED
- PRIORITY: 100
- TAGS: demos,agents,parked

The owner, 22 December: "I want 10 dedicated opus56 subagents to run until my token limit runs out. I want to max my usage. This is
unrelated to getting the release done, all subagents should use opus5.6 and do all work on branches. I want them to go through the
applications and demos one by one, improve the ones that can be improved, archive the ones that are not relevant anymore, and
fix/upgrade stuff in general. They can be as creative as they want. All of this work should happen on BRANCHES. I want different
branches with different ideas. This should not interfere in any way with tonights release. When I come back I want a bunch of
branches with different improvements that I can look through. Go."

- Trees work/swarm/tree-01 to tree-10, from round/22; branches `swarm/AREA-IDEA`, one idea each; nothing merged, nothing pushed.
- Builds and browser tests go through work/swarm/heavy, which waits while a round or the release's packaging runs (the file
  work/swarm/OPEN), gives three places at low priority, and wants 12 GB of free disk.
- Each branch has a line in work/swarm/index/AREA.md: what it changes, what was tested, what to look at.

Done when the owner has looked through the branches: each is then a task of its own, merged, or deleted.

## 24 December, morning: the demos as one page of links
- Owner, 09:57: "Keep MAXXXXING THIS until 4pm"; 10:16: "Keep maxxing everything. I like this way of showing demos".
- The way: each demo is hosted on the PC and played in Chrome on the real card before it is listed on http://127.0.0.1:9100 (`work/swarm/play-page/index.html`, user units `demo-*`). No scripts to run.
- Listed at 10:17, each on its own branch, nothing merged: street and reef (`swarm/engine-2`), bowl (`swarm/kintsugi`), tower (`swarm/babel`), room (`swarm/wm-3d`), two cities (`swarm/agents-city`), 3D parts (`swarm/tool-scad`), timetable (`swarm/tool-timetable`), jumping jack, pop-up card, paper desk, bell foundry (`swarm/jumping-jack`, `swarm/sandbox-popup`, `swarm/paper-desk`, `swarm/sandbox-bells`).

## 24 December, 16:00: what the page holds at the end
69 demos on http://127.0.0.1:9100, as user units `demo-*` from frozen copies in `work/swarm`; a restart of the PC stops them (`systemctl --user`, no file on disk). Nothing merged, nothing published.

| Demos | Branch |
|---|---|
| Six worlds with lanterns | `swarm/engine` |
| Creature from clay to the ruin | `swarm/creature-3` |
| Windows in a room | `swarm/wm-3d` |
| Seven stone games | `swarm/babel` |
| A match held still (glass), light, talk | `swarm/talk-answers` |
| Shattering glass, marbles, pouring, horn | `swarm/shatter`, `swarm/marbles`, `swarm/pour`, `swarm/horn` |
| Chimes, glass harp, bells, storm, sand figures, bowl | `swarm/six-upright` |
| Paper and candle toys, twelve | `swarm/candle-pyramid`; the village and the flip book with an agent: `swarm/paper-village`, `swarm/paper-cinema` |
| Jumping jack | `swarm/paper-alone` |
| Paper desk, bell foundry (agents) | `swarm/paper-desk`, `swarm/sandbox-bells` |
| Bridge, level, whale, Great Wave; six more tools | `swarm/tool-phone-3`, `swarm/tool-phone`; parts `swarm/tool-scad-3`; timetable `swarm/tool-timetable-2` |
| Cities of tests, compiler, sweep; history, sheet, lines, avalanche and others | `swarm/tests`, `swarm/sheet` |
| Every call, every byte, every moment, layers, films of a block, thought wall | `swarm/mojo-app-every-call`, `-every-byte-3`, `-strata-3`, `-time-block-2`, `-thought-3` |

**Tried:** Chrome on this PC's card, and its phone emulation (390x844 at scale 3), by scripts and by looking at still pictures. **Not tried:** a real phone, Firefox, listening to any sound.

**Known faults on the page:** the jumping jack's New shows no paper (20261224-152051-solo-back-to-rows); the creature keeps its old shape when the phone is turned while it runs, and may need more memory than a phone has (3.7 GB measured on the PC); the storm had 61 s of sound gaps in one play and none in the next, cause open.

What the demos lacked in the system is filed as tasks of 24 December, tagged `unlock` or by part (cher, input, gpu, seed).

**The owner's to decide:** which demos to keep. Then each kept branch is a task of its own and the rest are deleted.

## 24 December, 21:35: through the night
- Owner: "Continue working like this same amount of agents through the night. I'll check in tomorrow morning at 7am."
- The same ten agents go on, demos on the same page, nothing merged. The night goes into depth rather than number: known faults first, then one large step in each field. Last build 05:30, all committed 06:15, summary ready for 07:00.
- Mended by 22:10: the jumping jack's New shows its sheet at once (`serve-03-jack4`, goes round solo); the storm's 824 sound gaps came from the test reading every frame back, not from the demo (0 gaps in two plays of 40 s without it, 281 and 307 with it); the worlds' sign to the next lantern is plain (`tree-05p`).

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
