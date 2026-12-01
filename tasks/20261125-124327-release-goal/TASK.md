# 0.1.9's goal: Ladybird smooth on its own and on X through Qt, in the desktop; a visual package manager; true fullscreen; every open 0.1.9 item reconciled on main

- STATUS: CLOSED
- PRIORITY: 260
- TAGS: owner,release,0.1.9

The owner (2026-11-25, evening), planning the night: "pause the current chromium work, include the
packages that you got working in amy (if they are reasonably good) but just pause the work and
document the status in tatr. The main focus is to get Ladybird working smoothly both as standalone
and in X through Qt (included in the desktop image)." The package manager in the desktop "more
visual (but keep the full list/search stuff as well somewhere)": categories with icons, the icons
only in the desktop image. "For the applications, ideally they can run both in a window and in
fullscreen (where they take over the screen). Only include the stuff that works nicely in X on this
screen. Getting this working nice and smooth is my main goal for the next release."

Then: "I want to get all the work from your 'open for 0.1.9' into the release as well, get things
to a reasonable state and reconcile them on main with the other stuff. Also I want all the fixes
you mention in 'Open for 0.1.9' to go in with priority." On fullscreen: "ideally true fullscreen
(steal the whole framebuffer or something?) with some friendly shortcut to exit full screen mode
that is obvious and doesn't collide with other stuff. Only do this if you think it makes sense."
Three Opus 5.5 subagents for the night.

## Scope

- Ladybird on Qt, stable, tabs, the showcase videos: `20261125-043819-ladybird-stable`,
  `20261124-220902-ladybird-app`, `20261125-043016-desktop-names-favorites`.
- The package manager by category: `20261125-124327-amy-categories`.
- Fullscreen: `20261125-124327-fullscreen`.
- Chromium paused, status in `20261121-053435-chromium`; its packages in amy: d8 (on main), tsgo
  (staged on port/chromium, needs the 9 GB slot).
- The fixes, first: GIO's file information (`20261121-055631-statx-automount`), GLib's child watches
  (`20261121-221312-sigaction-nocldstop`), `recv` with MSG_NOSIGNAL (`20261124-215200-recv-nosignal`),
  a large program held three times (`20261125-040503-large-program-memory`), libcurl's redirects
  (`fix/libcurl-effective-url`), a broken pack download (`20261121-063157-pack-retry`), the save
  dialog (`20261121-063157-save-dialog`), descriptions of one line (`20261124-223726-short-descriptions`),
  Donna as a package and its time zone (`20261121-120305-donna-package`, `20261124-121706-donna-timezone`),
  the builder collision, Pi under tmux, Xsdl's partial presents, the paste into X programs.
- Then the rest tagged 0.1.9 (`tatr ls :0.1.9`) to a reasonable state: the deep hedger's GUI,
  Voxel Planet's stages, GTK applications, the GDK backend, SDL with both drivers.

## Plan for the night of 25 November

Three agents: Ladybird (everything inside Ladybird), the desktop (the session, Ladybird's images,
the package manager, the applications on X, fullscreen, X's smoothness), the core fixes. Round
019e merges into main when it passes; the next round takes their branches in the morning.

## State, 26 November 07:00

- Round 019e reached its fixed point but did not merge alone: its suites' failures were fixed and it
  was folded into round 019f (`integrate/0.1.9c`, unit `dolly-round-019f4`, started 04:36, in its
  image stage at 07:00). 019f carries Ladybird on Qt (port/ladybird `7966914ff`), the desktop's
  package manager by category, fullscreen and games on X (feature/ladybird-desktop `38836ad3a` and
  the man pages `5bceb0fdd`), the core fixes (fix/core-0.1.9 `2a0314ac4`) and Qt. Its
  python-browser fails until the seed round (`20261125-165033-mapping-descriptor`).
- Served, each passing its browser test from the served copy in Chromium and Firefox: Ladybird on
  Qt alone, 9065 (`b8be75569`); the desktop, 9069 (`21500c1e2`, GTK Ladybird).
- The seed round after 019f: `fix/core-0.1.9-mmap`, gpu@0's offscreen frame with 256 KiB replies
  and two kept frames, Xonotic and 0 A.D. on X, Ladybird's Skia SIMD, coalesced locals and poster
  fix, the category apps' check (`fix/category-apps`), the Xsdl frame boundary.
- Not started tonight: Voxel Planet's stages, the deep hedger (paused by the owner on 24 November).

## The owner, 26 November 07:40

- Voxel Planet and the deep hedger stay in 0.1.9: "just get them to a stable snapshot. There is no
  rush in getting the release out, I do not want to loose work on branches etc."
- Round 019f merges with its known python-browser failure: "Just merge, and fix later."
- So before the release: every branch ahead of main (77 at 07:40, 67 with commits whose patch main
  lacks) is merged, or recorded as superseded with the commit that supersedes it; work kept outside
  git (the deep hedger's `work/dh-trader/`) is looked at for what belongs in a branch.

## State, 26 November 21:45

- Main is round 019f's merge (`2f2e563da`) plus task notes: Ladybird on Qt, the package manager by
  category, the games on X, the core fixes of the 25th, Qt, GTK 4's dolly backend, the time zone in
  the runtime, libcurl's redirects. Merged with its six recorded failures ("Just merge, and fix
  later"); the four real ones are fixed for the seed round, the two GPU ones passed when rerun.
- The seed round, 019g (`integrate/0.1.9e`, `f53fbdd2e`, unit `dolly-round-019g`, from 16:02),
  carries what is left of this goal: Ladybird's stale view fixed and its page thread 7.9 s to 0.74 s
  per 10 s of video (port/ladybird `2b77205dd`), true fullscreen for gpu@0 programs (SHOW), the
  ClassiCube grab, Blender on X, the new tiles, Lean's icon, Xsdl's frame boundary and colour copy
  (feature/ladybird-desktop `efb7dee81`), thread stacks and mappings left untouched until used and
  Emacs's lost X connection (fix/core-0.1.9-mmap `412c96075`), the category apps' check, the rts
  test, Donna at `04bd905` (the owner's icon), the deep hedger's snapshot. Its second pass adds
  `integrate/0.1.9e-restart` (`b912d7603`): the games' pointer lock and the first key
  (fix/xsdl-pointer-lock `eb487480a`), the shown surface's texture race (fix/gpu-texture-race
  `ccfaa2fbe`).
- Closed today on 019f's evidence: statx-automount, sigaction-nocldstop, timezone-runtime.
- The owner, 21:40: no subagents; this session works toward the release.
- After the seed round passes: merge into main, serve the desktop on 9069 from its catalog, check
  Xonotic, 0 A.D. and Seven Kingdoms there (pointer lock, fullscreen numbers), close the tasks it
  proves, then a local release candidate. Waiting behind it: port/ladybird-next (video conversion in
  integers, Qt's changed rows, SIMD for Ladybird, the recv flag), feature/gtk-leftovers.

## Closed (1 December 2026)

Released in v0.1.9 (tag on `99f462dbf`, round 019z2, https://github.com/daugasauron/dolly/releases/tag/v0.1.9): Ladybird alone and on X through Qt, amy-gui by category, true fullscreen; every 0.1.9 branch on main (`20261126-074000-branch-reconciliation`).
