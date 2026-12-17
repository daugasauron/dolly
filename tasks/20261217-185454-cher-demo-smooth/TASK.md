# cher's demo, smooth: a thorough round of fixes on the version served 17 December (9157)

- STATUS: OPEN
- PRIORITY: 900
- TAGS: cher,ladybird,terminal,whitney,owner

## The owner, 17 December 2026, about 18:53 (trying cher on 9157: terminal, Ladybird, ImGui)

"This is getting somewhere, but a lot of feedback. The font in ladybird is not smooth, it should look
nicer. The icons are too small. Workspace 3 is perfect. Switching between workspaces is suuuuper
buggy and the terminal started to flicker etc. The keyboard switching does not feel good at all, the
menu shows/closes unexpectedly. Also the yellow/blue flicker thing happens A LOT in firefox. There is
a bug somewhere. This state is decent but things should be smooth. To a thorought round of fixes on
this version of the demo."

Then: "In the terminal when I'm trying to type there's like delayed keys or something that can't keep
up and just does completely weird things when I try to use it in a normal way."

## The items (each reproduced here, fixed, checked in Chrome and Firefox)

1. The terminal's typing: delayed keys, weird results in normal use (with Ladybird on 2 and ImGui
   on 3 running). First.
2. Workspace switching (leader + number): buggy; the terminal flickers after it.
3. The leader's keys: switching does not feel good; the panel (which-key) shows and closes
   unexpectedly.
4. Firefox's yellow/blue swap, often (tasks/20261215-230803-yellow-turns-blue): a bug to find, not
   a pref to ask for.
5. Ladybird's chrome: its text not smooth (ImGui's Iosevka), its icons too small.
Workspace 3 (ImGui's demo on whitney): right as it is.
