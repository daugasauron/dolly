# cher, the owner's morning round: fps, the panel, adele's bar, no tiling, keys as symbols, a launcher

- STATUS: OPEN
- PRIORITY: 960
- TAGS: cher,adele,mojo-terminal,whitney,owner,0.1.11

## The owner, 18 December 2026, about 07:30 (trying the merged cher on 9157)

"I'm trying it now. A bunch of feedback: 1. the FPS have gone from 150 last night to 70 now. Its still
good but I want to understand why, that FPS is important to me. 2. I told you to put the shortvut menu
on the left? you put it on the right? 3. I really like the minimal style of adele, but I want to add
some buttons/checkboxes in a bar at the top to do the *same* thing you can do with the keyboard, and
that indicates the current settings. The bottom tooltip is great but I want tho shorten the hjkl to
"hjlk/arrows - navigate", and add an adele dotfile to be able to hide the tooltip (on by default in
cher), and the top bar. 4. Remove the "tiled" thing completely. Either fullscreen or windowed is
enough. 5. Use symbols instead of writing "ArrowLeft" etc in the shortcut menu. 6. A bug I found in
the terminal (I think) in neovim, when I type ":" and then a space, the cursor doesn't move one step
forward to indicate the space. 7. Regarding the cher window moving stuff (with arrows), I want to
things. First I want hjlk as well as arrows, show like arrow symbol / h etc as the shortcut, with the
slash. Secondly, I want to be able to combine them, so I can do like ` -> c -> m -> left -> up to put
it in the top left quarter. It shouldn't stop there, when I'm happy with the position I either click `
again to close the menu or click anywhere on the screen to hide the shortcut menu. 8. The shortcut
menu should have "b" for back. 9. r "this file again" is not descriptive, maybe like reload config.
10. Remove "the" from "the files" and "the pacakges". Make it "file browser" and "package browser".
Btw this whole menu should be configurable in dotfiles. 11. Add "t" for terminal in the shortcut
menu. 12. add a small "launcher" that searches things on the path, with fuzzyfinding, like telescope
works in nvim. ~~ Separately, and this is the reason why I want each action in the "cher OS" to have
a shortcut, I want to scetch implementing the same cher system, but tailored for a smartphone, where
the shortcut menu is like swipe/touch friendly etc, add a sepatare tatr task to start on a sketch of
this. ~~ Ok thats all, continue working until 6pm tonight. No subagents."

The phone sketch: tasks/20261218-073207-cher-phone-sketch.

## Notes

- Item 2: the request of 17 December said "on the right instead of at the bottom"
  (tasks/20261217-211120-cher-keys-bar); now the left, as the default of `panel`.
- Item 10: the panel's entries and their words are already the keys file's
  (`~/.config/cher/keys`, the one file); the defaults change.

## Item 1, explained (07:37)

Measured in Chrome at 60 Hz, ImGui's demo animating on workspace 3 (fps-probe.mjs in the session's
scratchpad): last night's build (laneb-win e98c5fb40, served on 9158 for this) drew 92 frames a second
into gpu@0, the page showing 60, its bar "91 fps"; the merged build 60.2 drawn and shown, its bar
"59 fps". The core round reverted gpu@0's retirement of every frame at once (41653baaf: a page frame
retires the oldest frame a surface presented), so cher draws a frame only once the page showed the
last: the bar now counts frames a person can see. The owner's 70 suggests a screen above 60 Hz where
cher's cycle (a frame shown, FRAME to the windows, their draw, cher's compose) misses every other
refresh. The owner, on hearing it: "I just want everything to be snappy... What you say makes sense
so I dont think there's any problems just keep working on what i said earlier." Snappiness (key to
light) is the measure that matters (tasks/20261217-003108-feel-test).
