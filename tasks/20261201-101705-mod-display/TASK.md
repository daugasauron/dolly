# Module review: display@0, the terminal and programs' frames; the selection on Ctrl+Shift+C

- STATUS: CLOSED
- PRIORITY: 410
- TAGS: modules,host-modules

The owner (2026-12-01), on the audit's question about trusted code: "I want you to investigate and improve each module separately. Some modules should be more stable than others, if there's some weird one it doesn't matter much, GPU is mostly for show at this point, but runtime and display are very important."

Stability wanted: very important (the owner: "runtime and display are very important").

## What it owns ([`host/display/module.json`](../../host/display/module.json))

Imports: none.

- `host` (469 lines): [`host/display/display.mjs`](../../host/display/display.mjs)
- `kernel` (582 lines): [`host/display/kernel.c`](../../host/display/kernel.c)
- `client` (186 lines): [`host/display/client.c`](../../host/display/client.c)
- `contracts` (116 lines): [`host/display/dolly-display-0.wat`](../../host/display/dolly-display-0.wat)
- `headers` (302 lines): [`host/display/display.h`](../../host/display/display.h), [`host/display/display-abi.h`](../../host/display/display-abi.h)

Audit findings that belong here: arch-04 (trusted page code without a bound).

## The review

What the module gives and to whom; whether each file it names is its own; its open tasks
(`tatr ref`, `grep -rl display@ tasks/`); its tests and what they leave out; defects found.
Fixes that stay inside the module are made and tested in both browsers; a change to its contract
or to another module is written here for the owner, not made.

## Done when

A dated State here says what was reviewed, what was fixed (commits, tests) and what is left.

## State, 1 December 2026 (night review)

Reviewed: `host/display/display.mjs` (469 lines: the Worker's mailbox transport, the
presenter, the page side), its contract and kernel side, and the open tasks that name it.

- The presenter copies a frame once out of shared memory, sets each pixel's fourth byte and
  paints: measured in Node 22 on a 1920×1080 frame, the copy 0.31 ms and the alpha pass
  0.57 ms more; a 32-bit OR is slower (1.10 ms). Kept as it is.
- Idle cost: with no frame and no lease the presenter requests no animation frames and waits on
  the frame sequence (`Atomics.waitAsync`); the kernel's service tick wakes it.
- Every value read from the mailbox is checked before use (frame index, size, stride, capacity,
  addresses), and the frame is re-read when its sequence moved during the copy: a guest that
  writes the mailbox under it gets a fatal error, not a wrong read.
- The kernel side (`host/display/kernel.c`) checks the mailbox layout word by word at compile
  time; a lease is found by generation and owner PID together, leases nest at most four deep, a
  process's lease goes with it; the page's surface and palette are read under a sequence (odd
  while the page writes, re-read after) and applied on a later tick when torn.
- Open tasks touching the display are of its users (Godot pacing, Ghostty GTK, PhotoCraft's
  frame, Xsdl), not of the module.
- Nothing to fix found in the module; the documents (`docs/display.md`) were rewritten from the
  code.
- For the owner: the two framebuffers are allocated at the largest frame, 36 MiB each, when the
  display installs (`host/display/kernel.c:274`): 72 of the 81 MiB of kernel memory the audit
  could not attribute (perf-03). The driver gets both and their capacity once
  (`initialize`, `host/display/display.h:211`), so sizing them to the surface means a new driver
  ABI and a Ghostty plugin built for it: a seed round. Untouched pages are not resident, so today
  it costs `/proc/memory`'s figure and 72 MiB of the kernel's 8 GiB maximum, not the tab's memory.

The integrator's answer to the owner's "What do you think?" (1 December): leave the framebuffers as they are. Growing Wasm memory by the 72 MiB adds 1.7 MiB of resident memory in V8 and a 1280x720 frame 3.5 MiB (perf-03); sizing them to the surface needs a new driver interface and a seed round for no measured gain. No answer from the owner yet.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 1 December. No review was made since the owner's request of 1 December. When reviews resume, runtime@0 and display@0 come first (the owner: "runtime and display are very important").
