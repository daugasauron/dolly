# The desktop's package manager by category with icons (Media, Games, Programming, Tools, ...), the full list and search kept; icons only in the desktop image

- STATUS: OPEN
- PRIORITY: 235
- TAGS: feature,desktop,amy,owner,0.1.9

The owner (2026-11-25): "make the package manager in that image more visual (but keep the full
list/search stuff as well somewhere). I want some categories with icons (only keep these icons in
the desktop image, shouldn't leak), for example; Media: photocraft, godot, blender. Games: xonotic,
0AD. Programming: go, mojo, python, etc. Tools: emacs, neovim, etc." Only applications that work
nicely in X on the desktop's screen are listed by category. And: "of course it should be able to
install pi agent!" (the `pi` package): Pi installs from the category view and opens in a Ghostty
window. Goal: `20261125-124327-release-goal`.

## Done when

- amy-gui (`demos/desktop/amy-gui`) opens on a view of categories, each a row of applications with
  their icons; one installs, opens and removes from there; the full list and its search stay one
  click away.
- The categories and icons are a package only the desktop image installs. amy's index and every
  other image are unchanged.
- Every application listed by category was opened on the desktop in Chromium and Firefox, in a
  window and fullscreen (`20261125-124327-fullscreen`); one that doesn't work nicely is left out,
  with what fails recorded here.
- A browser test of the category view in both browsers, Pi's install and start among its steps.

## The owner tried it (2026-11-25, 23:50, desktop at bc0c17eeb served on 9069)

"Ok it's great. I want icons for stuff. Classicube is completely broken from the package manager
on the desktop. I like the package app now but I don't like the install/open/remove buttons (one
row if not installed, 2 when it is), so fix that design."

- Every tile gets a real icon: the project's own where it has one (licence recorded), otherwise
  one drawn in the desktop's look. No first-letter tiles.
- ClassiCube from its tile: reproduce the owner's steps in both browsers, fix, test.
- A tile keeps one size and one row of actions in every state: one primary action (Install, then
  Open) and Remove beside it on the same row once installed; an install in progress shows in
  place of the button.

The owner (2026-11-25, 23:55): "I want to add donna to the desktop package manager." Donna's tile
(its own icon, `donna.svg`) installs the `donna` package and opens `donna run default`: a GTK window
with a nested Dolly session. Tested from the tile on the desktop in both browsers, to the nested
shell's `echo $((6*7))` printing 42, as `demos/donna/test/donna-browser.mjs` does on x11-desktop.

## The owner, 26 November 08:10: everything that works, as a tile

"Also for desktop agent, I want to add all these things to the package manager. Currently godot
works nicely but it's not a package with an icon." (The desktop on 9069 is `21500c1e2`, from before
the Godot and Lantern Drift tiles of `3a1503256`.) So every program that works on the desktop gets
a tile with its icon: Godot's editor and the Godot games (Lantern Drift, Voxel Flyover, Voxel Planet,
Truck Town, Dodge the Creeps and the rest that run on X), PhotoCraft, Blender once its window reaches
X, Xonotic and 0 A.D. (kept: the frame-rate rule is dropped, true fullscreen makes them fast), Donna,
and the terminal programs. One that does not work is named here with why.

## The owner, 26 November 12:40: Donna's icon

"the icon for donna is awful. Looks like a simpsons character. I like the profile and color scheme
but the contours are not nice make it cooler." A first redraw (Donna `cce90e6`, smooth hair with
strands): "Still looks horrible. Make it more minimalistic". Redrawn in Donna's checkout, `124c9c6`
(`dolly/donna.svg`): the same yellow on dark, one silhouette of the singer's head tilted up, hair
swept back, and the microphone; no inner lines. The owner: "This one is ok", "But add a hand holding the mic": `76969f8`, a fist on the handle with finger lines: "That hand is awful try again"; `2b2f17f`, a fist part of the silhouette: "Still shit. Make it more womanly, and it should hond the mic at an anglenot just go straight up at it"; `ba98059`, the microphone tilted toward her mouth in a slim hand on a slender forearm: "Still awfull. Just go with minimal.svg without the hand for now"; `04bd905`, the silhouette of `124c9c6` again. At the
seed-round cut: the desktop's prepare copies it into the tile (amy-categories' pin follows), and
`DOLLY_DONNA_COMMIT` moves to `04bd905` so the donna package's own entry shows it too (that takes
Donna's `4948778`, the session's time zone, with it). Done when the tile shows it in amy-gui
(nanosvg) in both browsers.

The tile's copy drifts: `demos/desktop/prepare-sources.sh` copies `dolly/donna.svg` from Donna's
working tree, so a desktop build picks up whatever is there (port/ladybird `43adc183a` pinned a draft
made during the redraws). At the cut it reads the file at `DOLLY_DONNA_COMMIT` instead
(`git -C "${DONNA_CHECKOUT}" show "${DOLLY_DONNA_COMMIT}:dolly/donna.svg"`), with the pin at `04bd905`.
