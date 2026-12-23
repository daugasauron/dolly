# `sed -i` doesn't exist in Dolly, and it is the command coding agents change files with

- STATUS: OPEN
- PRIORITY: 200
- TAGS: commands,agent-experience,unlock

## State

Found on 24 December 2026 by agent 03 of the demo swarm; nothing is changed.

## The finding

An agent in the pop-up card's sandbox (`swarm/sandbox-popup`) was to move a boat. Its command was `sed -i`. Dolly's own `sed` has no `-i`: it prints its usage and leaves the file as it was. Ten times out of ten, in two folders, with and without a window reading the file. The agent's answer was scripted and claimed success, so for hours the fault looked like the window's.

A real model sees the error and tries something else, which costs a turn each time; one that doesn't look says that it changed what it didn't. Other traces of the same gap:
- five recipes write a copy and move it (20261224-021857-slop-differs-from-sh);
- the company workspace got the package `toybox` for `sed -i` and `grep -rn`, `-A`, `-o` (20261223-160500-toybox-for-the-company-workspace). The card's and the box's images take it now too.

## Ways to do it

1. `-i` and `-i.SUFFIX` in Dolly's `sed`: write beside the file, then rename over it, so that a failure loses nothing. The rename has a fault of its own while the disk is full (20261222-001023). `sed` is in the seed, so it goes with a core round.
2. Every image with an agent installs `toybox` (0.3 MB). No core change; each image pays for it, and somebody has to remember it.

Recommended: 1 in the next core round, 2 until then.

## Done when

`sed -i s/a/b/ FILE` changes the file in the base image, `sed -i.old` keeps the old one, and a failed write leaves the file as it was; a row in `test/fixtures/shell.json`.
