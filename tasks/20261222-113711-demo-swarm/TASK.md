# Ten agents go through the applications and demos, on branches

- STATUS: OPEN
- PRIORITY: 100
- TAGS: demos,agents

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
