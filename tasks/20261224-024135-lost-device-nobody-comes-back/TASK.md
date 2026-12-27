# When the browser takes the GPU away, the page tells every program how to come back, and no program does

- STATUS: CLOSED
- PRIORITY: 210
- TAGS: audit,gpu,cher,whitney,godot,craft,phone,parked

## State
Found by reading, 24 December 2026, at main 4a8ea7f9a. Not run. Nothing is changed. The page's side was made on 14 December (20261213-005832-chromium-device-lost-load), which left "programs take up recovery one at a time". None has: `git grep ENODEV`
in `demos/` finds no program that acts on it. That a browser takes the device from a phone's tab in the background is generally known, not measured here.

## The finding
**What the page says.** `host/gpu/worker.mjs:299-306`: every open scope is marked lost, its surfaces are shown no more, and each later request but CLOSE answers ENODEV. `docs/gpu.md:31-33`: CLOSE and OPEN again, on a new device. This part works and is tested
(`test/gpu-render-browser.mjs:147-164`: the next program draws).
What the person sees: the GPU's canvas goes and what lies under it shows (`host/gpu/gpu.mjs:128-137`). The reason goes to the browser's console alone, and the indicator still names the card.

**What each does with ENODEV:**

| Program | Then |
| --- | --- |
| cher, phone-shell | `mojo-gpu` opens its scope once (`demos/mojo/Dollyfile-max`, `open_device`: `if (opened) return`). The next draw or present raises, nothing catches it, the manager ends and every window with it (A5-one-buffer-ends-the-desktop has the path) |
| solo | catches the import and the present: goes on, black, for ever |
| whitney, Mojo | `present` raises: the program ends unless it catches |
| whitney, C | `whitney_present` answers -1 from then on. The window stands still. Few programs look |
| Godot | `rendering_device_driver_webgpu.cpp:339`: prints an error for each batch and goes on. The game runs unseen, its sound too |
| wgpu's port (the Craft programs) | `demos/craft/platform/wgpu/mod.rs:1272`: `set_device_lost_callback` throws the callback away. The refused batch becomes an ordinary error, which panics where the program set no handler (:403); the next surface is still called `Good` (:1735). A document not saved is gone |

So six answers, none of them the one in the contract. The start is right everywhere: a program begun after the loss works, and tina's `Compositor` falls back to the CPU when it cannot open.

## Ways to reconcile
Recommended, one at a time, no core:
1. **cher and phone-shell first**: everything else hangs on them. `mojo-gpu` closes and forgets its scope on ENODEV, so that a new `Device()` opens a new one; the manager makes a new compositor and fills it from the windows' files. Windows with a surface must draw again: a RESIZE to the
   size they have tells them.
2. **whitney**: the same inside `present`, once, then the whole window drawn at the next FRAME. Images made by the program are kept on its side already (`images`), so it need not know.
3. **wgpu's port** keeps the callback and calls it, and answers `Lost` for the surface. What the programs do with that is upstream's.
4. **Godot**: say it once and end with a message, or leave it. Upstream makes no new device either, as far as known.
5. The page: one line for the person, where the indicator is.
Or: a manager that ends is started again by the session. Its windows' programs live on, since their files are the kernel's. Cheap, but each program on the GPU still has its own loss.

## Done when
With the test's `gpu-lost-worker.mjs`, a device destroyed under cher with a terminal and one whitney window: both windows are on the screen again within five seconds and take keys.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
