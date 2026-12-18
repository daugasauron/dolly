# The kernel's window resize to the same size blackens the frame and ends the manager's scanout

- STATUS: CLOSED
- PRIORITY: 600
- TAGS: kernel,windows,core-batch

## Found (17 December 2026, 16:39)

`kernel/windows.c` `resize()`: any `size W H` truncates the window's frame to black and, for the
window a manager scans out, sets `scanout_id = 0` ("Another size: the manager asks again"), the size
unchanged or not. solo asks again only when the front window or the display's size changes
(`demos/cher/solo.mojo`), so a same-size resize leaves it believing the window is scanned out while
the kernel shows nothing new: Ladybird on whitney answered its first RESIZE (to its own size) with
`whitney_resize`, and under solo the screen kept its first frame
(tasks/20261217-003904-ladybird-ui-dolly, finding 2). The same `scan_out` also ends the scanout when
the display has no buffer (`scanout_id = 0` on a NULL `dolly_display_scanout_buffer`), which solo
cannot see either.

## Done outside the core

whitney's `Window.resize` does nothing at the window's own size (laneb-win c5ebe3b39), so whitney's
programs no longer meet it.

## The core change (next core round's batch, not before)

- `resize()` at the window's own size: nothing (no truncate, the scanout kept).
- A scanout that ends (`scan_out` without a buffer, a resize) tells the manager, so it can ask again
  (a change record of the window), or keeps the window's id and retries at the next damage.
- Verify: Ladybird on whitney under solo shows its page (the test of
  demos/ladybird/test/ladybird-whitney-browser.mjs run under solo as well as cher); cher's tests.

## Closed (18 December 2026, 18:59)

Done outside the core: whitney's Window.resize does nothing at the window's own size (c5ebe3b39), so no program meets the kernel's blackening; the kernel's own handling waits for a round with a reason to touch it.
