# With about 40 xeyes on the desktop the pointer stalls; Slop starts at most 32 in the background

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: bug,desktop,x11,slop

Found by the night's video work (work/videos-2026-11-29/NIGHT.md, takes xeyes1 and army1, 29-30
November, the 0.1.9 candidate on 9075):

- With about 40 xeyes running on the desktop (Pi's take, and army1 with no model at all) the pointer
  stops moving on the X server and no pair of eyes follows it; with 1 or 16 xeyes every pair follows
  the page's pointer (eyes-probe.mjs, army2). Not measured: whether the X server is saturated by 40
  clients each asking for the pointer, or something else stalls. The System Monitor showed 664 MiB
  for the 40 (16.6 MiB a pair).
- Slop keeps at most 32 programs started with `&` that `wait` has not collected
  (`background_programs[32]` in programs/slop.c) and refuses the next ("too many background
  programs; `wait` collects them"), while the kernel holds 56 processes. Whether 32 should follow the
  kernel's limit is open.

## Done when

The stall is reproduced and its cause measured, then fixed or recorded as a limit; Slop's limit
is decided.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 30 November. A stress case (about 40 xeyes).
