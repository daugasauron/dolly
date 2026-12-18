# cher's loop makes no system call that carries nothing

- STATUS: CLOSED
- PRIORITY: 645
- TAGS: cher,tina,performance

## State (17 December 2026, 09:40)

Not started. Step 7 of `work/fable-cher-plan/PLAN.md`. Gate:
`tasks/20261217-003102-feel-baseline`'s count of cher's kernel calls per frame shown (budget 8)
and per second while waiting (budget 100 until `tasks/20261217-003107-frame-descriptor`, then 0).
Only `demos/cher` and what cher alone calls in `demos/tina`; rebuilds the cher image.

## Why

Every system call is a round trip through the one kernel Worker, which also serves the app, the
terminal and every GPU dispatch (`page/process-supervisor.mjs` `#syscall`). This morning's trace on
the SDL path had that Worker 12% in `Atomics.notify` of answers. Read from the code at 6bcaa1f17:

- `demos/cher/cher.mojo` calls `manager.changes(changes)` on every pass of its loop, whether
  `poll` said `/dev/win/wm` is readable or not, and `Manager.changes`
  (`demos/tina/tina/windows.mojo`) reads until EAGAIN: two `read`s when there is something, one
  when there is nothing.
- While a present is on its way `Pace.timeout()` is 1 ms: each pass is `poll` + that `read` +
  `Display.shown()` (`dolly_display_wait_frame` with no wait), every 1 to 4 ms (the kernel
  Worker's timer; browsers clamp nested timers to 4 ms).
- `Manager.deliver` writes one record a `write`: two a frame for a 125 Hz mouse, more for a faster
  one.
- `Manager.changes` allocates and zeroes 64 KiB each call.

## Steps

1. Count first: cher's calls per frame shown and per second of waiting, from the baseline's trace.
2. `cher.mojo`: read `/dev/win/wm` only when `ready[0].revents & POLL_IN`.
3. `tina/windows.mojo` `Manager.changes`: one `read` into a buffer the Manager keeps; read again
   only if the read filled it. feature/tina-library (queued for the next round) changes the
   client half of this file, not the Manager: keep the edit inside `Manager` so the two merge.
4. `Manager.deliver`: the records for one window, in order, in one `write` (the events file is a
   kernel pipe of 128-byte records, `kernel/windows.c`). Check what the pipe does with a write
   that fits only in part: if it takes whole records up to its room, the rest are the dropped
   ones (DROPPED before the next that fits, as now); if it can split a record, keep one `write`
   a record and say so here.
5. The wait for the page's frame, as far as demos allow: with step 2 a pass is `poll` + `shown`.
   Try one call instead of two: `Display.wait` with a deadline blocks on the frame but not on
   input, so it cannot replace `poll`; measure whether a `poll` timeout of 2 ms loses anything
   against 1 ms (FRAME up to 1 ms later, half the calls). Keep the figure that gives the better
   N3; write both. The real fix is the frame as a descriptor
   (`tasks/20261217-003107-frame-descriptor`), which is core and waits for the round.
6. `demos/cher/shell.mojo` (the phone's) and `solo.mojo`, `nest.mojo` have loops of the same
   shape: apply 2 where they call `changes` unconditionally; no other change there.

Not here: dropping or merging pointer moves. The app reads every record that came and draws once,
so merging saves nothing but bytes, and a drawing program wants every sample.

## Verify

- cher's kernel calls per frame shown during the drag: at most 8 (before: the baseline's count).
- cher's calls per second while idle on workspace 1 with nothing typed: at most 2 (N5).
- cher's calls per second while a present is on its way: written down before and after; the
  target of 0 belongs to the frame descriptor.
- The harness: N1, N2 not worse; N3's median not higher than before.
- `demos/cher/test/cher-desk.mojo` natively; `cher-browser`, `workspaces-browser`,
  `spaces-browser`, `nest-browser`, `phone-shell-browser`, `surface-browser`: 10 of 10 alone in
  each browser (a manager that misses a readable `/dev/win/wm` hangs them, which is the point).

## Done when

The counts are inside their budgets or the remainder is named as the frame descriptor's, the tests
pass 10 of 10, and the before-and-after table is in this task.

## Closed (18 December 2026, 18:59)

Not done: the loop's empty calls were not counted; the frame descriptor (tasks/20261217-003107-frame-descriptor) would remove most of them, and neither is planned now.
