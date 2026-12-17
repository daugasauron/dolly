# A sketch of cher for a smartphone: the same commands, the shortcut panel made for touch and swipes

- STATUS: OPEN
- PRIORITY: 700
- TAGS: cher,phone,touch,design,owner

## The owner, 18 December 2026, about 07:30

"Separately, and this is the reason why I want each action in the "cher OS" to have a shortcut, I
want to scetch implementing the same cher system, but tailored for a smartphone, where the shortcut
menu is like swipe/touch friendly etc, add a sepatare tatr task to start on a sketch of this."

(From tasks/20261218-073206-cher-morning-feedback.)

## Starting points

- Every command of cher is a key in `~/.config/cher/keys` (tasks/20261217-211120-cher-keys-bar): the
  same table can be the phone's, its groups the panel's pages.
- `demos/cher/phone-shell.mojo` is a phone's window manager over aretha@0 today (one window shown at
  a time, a home of tiles); touch@0 gives the page's touches.
