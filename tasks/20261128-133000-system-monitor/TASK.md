# System Monitor: memory of the system, its files and every running program, on the desktop

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: feature,desktop,kernel,owner

The owner (2026-11-28, 13:15): "Add a "system monitor" application thats included by default in amy
and is on the desktop. I want to see how much memory the system has available, how much of it the
filesystem uses, how much any running application is using etc. Ideally like a visual
representation of all running apps across the memory available. Be creative and compare with
similar tools." Before the 0.1.9 release.

## Design

Where the numbers are: the kernel knows its own memory, its maximum (`DOLLY_KERNEL_MEMORY_MAXIMUM`)
and, with a counter, the bytes its files' contents take; the page's supervisor knows each process's
committed Wasm memory (`memoryBytes`, the budget's count) and the budget (4 GiB). A new supervisor
export, `dolly_process_memory(pid, bytes)`, hands the kernel each process's figure as it changes
(pid 0: the budget), and the kernel shows them all in `/proc/memory`, beside `/proc/processes`.
Programs read files, as ps does; no new browser capability. Donna, whose supervisor contract changes
with it, calls the export too.

The program, `system-monitor` (Zig and Dear ImGui, as amy-gui): a map of the memory, each running
program a block sized by its memory in the programs' budget, beside the kernel's memory with its
files; a table of the programs (PID, memory, command line) sorted by memory; the totals over time.
Compared with: GNOME System Monitor's Resources (history), htop/btop (meters and a sorted table),
macOS Activity Monitor's memory, WinDirStat and Baobab's treemaps (here for memory).

## Done when

The desktop has System Monitor (preinstalled, its icon on the desktop, in amy's System category),
and a desktop test in Chromium and Firefox sees the programs it starts appear in it with their
memory, the kernel's files, and the budget.

## Findings (28 November)

- Built on `feature/system-monitor` (`349394f09`), merged into `integrate/0.1.9j` (`2460d59ba`):
  `demos/desktop/system-monitor/` (Zig, cimgui), its package, its tile in amy's System category, an
  icon on the desktop and Ctrl+Alt+S (Ctrl+Alt+M is IceWM's menu). `/proc/memory` in
  `docs/process-model.md`, the sizes in `docs/browser-boundary.md`.
- The first desktop run (Chromium, `build/desktop-evidence/chromium-system-monitor*.png` in
  work/sysmon) drew the map, the kernel column and the table, a second monitor over Ladybird too, but
  Xsdl, IceWM, PCManFM and Ladybird each at 8 GiB: a threaded program's shared memory takes its
  maximum as it starts (Chrome's late size checks), so its size says nothing of its use. Fixed in
  `a4fa49dfc`: crt1 exports `dolly_heap_break`, the address of the heap's break, which the process
  Worker (and Donna, `3f0cba2`) reads for a threaded program; the kernel's figure is its malloc's
  in use, as `df`. Every program is linked again: round 019r, a full rebuild, with the WAMR fix
  (task wamr-zero-memory) that waited for one.
- `threads-pthread.c` checks a threaded program's figure grows by a 64 MiB block and stays under
  1 GiB; `process-lifecycle.c` checks the budget, the kernel's lines and the files' growth.

## Seen in the pi-deeper take (29 November, 15:17)

With Wine running inside Donna on the desktop (9073, feature/pi-desktop), the monitor showed
"17 running, in the budget" over a bar of 6.73 GiB of 4.00 GiB, Donna at 3.96 GiB. The budget only
holds back fan-out spawns, so programs can be over it, but the note says "in the budget" whatever
the sum is: over the budget it should say so. Donna's figure is its heap break; that it is near
4 GiB fits the inner kernel's and Wine's memories Donna allocates, not yet measured.

## State, 5 December 2026

The done-when is met: the System Monitor is in v0.1.9 and on main (its ImGui now the `cimgui`
package's, pkg-03), and round 5 passed `demos/desktop/test/system-monitor-browser.mjs` in Chromium
and Firefox (`work/night-1201/build/round-seed5-demos.log`). Left, the defect seen on 29 November:
`demos/desktop/system-monitor/system-monitor.zig:363` writes "{d} running, in the budget" whatever
the programs' sum; over the budget it should say so.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 5 December. The owner's feature request of 28 November, not started.
