# `sed -i` needs a package in Dolly, and agents reach for it before they read that

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: commands,agent-experience,parked

## State

Found on 24 December 2026 by agent 03 of the demo swarm; nothing is changed. The gap itself is known: `demos/pi/SYSTEM.md` tells Pi that `grep` and `sed` are POSIX (no `grep -r`, no `sed -i`) and that `amy install toybox` brings ones that have them.

## The finding

The agent in the pop-up card's sandbox (`swarm/sandbox-popup`) was to move a boat with `sed -i`. The base image's `sed` (sbase) printed its usage and left the file as it was, ten times out of ten. The scripted answer claimed success all the same, so for hours the fault looked like the window's. The script was wrong; but the command is the first one many models try.

Two of tonight's sandboxes (the card, the box) and the company workspace (20261223-160500-toybox-for-the-company-workspace) had to add `toybox`, each after somebody noticed. Five recipes write a copy and move it (20261224-021857-slop-differs-from-sh).

## Ways to do it

1. Every image with an agent in it installs `toybox` (0.3 MB), and the lines about `grep` and `sed` leave `SYSTEM.md`. Packages only.
2. `-i` in the base image's `sed`, a patch to sbase: seed, so a core round. Not worth one by itself.

Recommended: 1.

## Done when

In every image with an agent `sed -i s/a/b/ FILE` changes the file, and a test of those images says so.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
