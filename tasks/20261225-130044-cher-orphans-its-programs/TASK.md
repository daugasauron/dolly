# A launcher that starts programs with `&` can open none that takes the page (01, 25 December 2026)

- STATUS: OPEN
- PRIORITY: 230
- TAGS: cher,processes

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

No need of the core: cher's own fault, mended on `next/cher`. Written down for the next author of a launcher.

**Seen** (cher4, one run by hand, 12:41): the finder installs Blender, and nothing opens and nothing is said. From cher's own terminal
Blender's log ends after 0.8 s: `GHOST: Dolly's display: Resource busy.`, `Blender quit`. By the page's address the same Blender opens.

**Cause:** `dolly_display_acquire` gives the page only to a descendant of the process that holds it (`host/display/kernel.c`,
`docs/display.md`), else EBUSY. cher ran each program as `system("COMMAND &")`. That shell ends at once, and the kernel sets the
parent of what it leaves to 0 (`process-kernel.c`): the program descends from nobody. By address it was cher's own child. From the
sources, not run: godot-editor, Xonotic and 0 A.D. are the same case, and so is a program opened by a process that then ends (enya).

**Rule:** start with `posix_spawn` (cher's `manager_start`) and reap with `waitpid(-1, NULL, WNOHANG)`; a helper that ends asks the
holder to start it (`run COMMAND` in `/tmp/cher/command`). `COMMAND &` in a shell that lives on is fine.

**Left:** `cherctl open` leaves a process of its own behind and ends, so a program that takes the page more than a second after its
start gets EBUSY there too (from the source, not run).

**Test:** `demos/enya/test/enya-browser.mjs`, `overThePage`: from enya, from a shell, from a shell with `&`, and one that ends with an error.
