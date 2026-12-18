# The page's frame as a descriptor a manager polls: no system calls while waiting for a frame

- STATUS: CLOSED
- PRIORITY: 600
- TAGS: core,kernel,display,aretha,cher,performance

## State (17 December 2026, 09:40)

Not started. Step 7 of `work/fable-cher-plan/PLAN.md` (its last part): the one core change this goal proposes. A
design and a branch now; it lands with the next core round's batch (with feature/terminal-at-open
and feature/tina-library), never alone. Gate: after `tasks/20261217-003104-cher-loop-calls`, cher
still makes more than 100 kernel calls a second while a present is on its way.

## Why

A manager must do two things at once: route input and windows' changes as they come, and act when
the page has shown a frame (tell the windows FRAME, compose the next). The first is a `poll` over
`/dev/win/wm` and `/dev/input`. The second is display@0's `dolly_display_wait_frame`, a call that
either blocks, deaf to input, or answers at once. So `demos/cher/pace.mojo` polls with a 1 ms
timeout and asks `Display.shown()` each pass: two to three system calls every 1 to 4 ms for as long
as a frame is on its way, which while dragging is always. Each goes through the one kernel Worker
that every program and the GPU's dispatch share.

The interface is not general enough: the frame is an event, and events a program waits for
together are descriptors ("Make the interface general: files, descriptors, streams", AGENTS.md).
Linux has the same shape: a page flip is an event read from the DRM descriptor; a timer is a
timerfd.

## The change

A device file the display's lease holder opens, readable when the page has shown a frame since
the last read; a read returns the sequence (4 bytes) and consumes it. `poll` over it, the windows
and input then needs no timeout.

- Where: display@0's kernel side (`host/display/kernel.c`), as `/dev/input` is input@0's
  (`host/input/kernel.c`: `.device_file = "input"`, `open_device`). The name: `/dev/frame`.
  aretha@0 is not the place: the frame is the display's, and solo and a program on the lease
  alone want it too.
- The kernel already has all it needs: `display_mailbox.animation_frame_sequence`, which the page
  adds to and notifies at each animation frame (`host/display/display.mjs`, around line 120), and
  the runtime already tries blocked calls again on that notify (`serviceOnNotify`, display.mjs
  around line 459). The file's `poll` compares the sequence with the opener's last read.
- No page code, no import, no mailbox word, no header a program includes, no client function: a
  program opens a file. So display@0's ABI digest does not change, and no image rebuilds; the
  kernel's pin does (as aretha-module's did). Check this with `npm run build:runtime` before and
  after: the same image inputs.
- `dolly_display_wait_frame` stays: existing programs use it.

## Weighed (before any of it is built)

- What it rebuilds: the kernel (its pin in `config/source-pins.sh`, `Dollyfile-kernel`). No image,
  if the digest check above holds. If it does not hold, stop and write here what reached the seed.
- Why not outside the core: a process cannot learn of the page's frame except from the kernel; the
  demo-side forms are the 1 ms poll (what this removes) or a helper process blocked in
  `wait_frame` writing to a pipe (a process and two calls a frame for what is one bit).
- What it is batched with: the next core round, with the aretha module's follow-ups.
- What failed earlier: display@0 gave the frame as a call when its first user (the terminal's
  plugin) had nothing else to wait for; the window system's contract (design v0, section 3)
  listed `/dev/input` and `/dev/touch` as pollable and missed the frame. `docs/display.md` gains
  the file where it lists them.
- Perimeter: none. The sequence is the page's own count, already in the mailbox; the kernel is
  assumed the attacker's either way. `docs/browser-boundary.md` does not change; say so in the
  commit.

## Steps

1. Count cher's calls while waiting, after cher-loop-calls: the number this is for.
2. On a branch from the round's branch (`feature/frame-descriptor`), not in `work/night-1201`:
   `host/display/kernel.c` gains the device file (who may open it: the shown lease's holder or
   its descendant, as the lease itself; EBUSY or EPERM otherwise, never success without effect);
   `docs/display.md`; a step in `test/display-browser.mjs` (a program polls `/dev/frame` and
   `/dev/input` together: it wakes for each, and makes no call between frames, counted on the
   page's side).
3. `demos/tina/tina/leases.mojo`: `Display` opens it; `Display.frames` is its `File`.
   `demos/cher/pace.mojo`: `timeout()` goes; cher polls a fourth descriptor
   (`demos/cher/cher.mojo`); `shown()` is the read. Where the file does not exist (an older
   kernel: ENOENT), tina's Display falls back to today's call and cher to its timeout, until the
   round after; then the fallback is deleted.
4. Verify on the branch with a targeted kernel build before the round: the tests below.

## Verify

- cher's kernel calls a second while a present is on its way: 0 between frames (before: step 1's
  count). Per frame shown: at most 8 in all.
- The kernel Worker's busy share during the drag, from a trace: before and after.
- The harness: N3's median lower by up to the poll's old period; N1, N2 not worse.
- `test/display-browser.mjs`, `display-cursor-browser`, `terminal-browser`, `hostile-kernel-
  browser`, `perimeter-browser`, and cher's and whitney's tests: 10 of 10 alone in each browser
  before the round.
- `npm run build:runtime`: the image inputs unchanged.

## Done when

The file is in the kernel of a passed round, cher waits on it, the 1 ms poll and its fallback are
gone from `demos/cher` and `demos/tina`, and the counts above are in this task.

## Closed (18 December 2026, 18:59)

Not done: a core change with no batch now; cher's pacing waits on display@0's frame count, a millisecond at a time.
