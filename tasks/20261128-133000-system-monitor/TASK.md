# System Monitor: memory of the system, its files and every running program, on the desktop

- STATUS: OPEN
- PRIORITY: 200
- TAGS: feature,desktop,kernel,owner,0.1.9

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
