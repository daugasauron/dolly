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
