# A program can send the page more than it takes, or take the focus again and again

- STATUS: CLOSED
- PRIORITY: 110
- TAGS: audit,boundary,host-modules,runtime,parked

## State
Found by reading, 24 December 2026, at main 069e5a4c0. Not run: that the page falls behind is a guess, that nothing holds the sender back is
read. Nothing is changed. Still so on round/0.1.12 (edf841846).

## The finding
None of these gives a program any authority. They can fill or annoy the tab. Two of the same kind were mended as faults in
`tasks/20261201-093700-arch-03` (console@0's flood, 15.8 GB in 26 s; the refusal notices).

- **Boot text.** `dolly_bootstrap_write_bytes` copies up to 1 MiB and posts it, each call, with no answer awaited
  (`host/runtime/runtime.mjs:301-306`). The log keeps 1 MiB (`page/build-log.mjs`), the queue before it keeps all. An ordinary program reaches
  it too where no display is attached (`kernel/dolly.c:97`, `:157`): `yes` as the program of a page without `display@0`.
- **A download.** Each write adds a Blob part and posts a progress message (`host/download/download.mjs:133-139`). For an
  honest kernel the file's size is the end of it; the trusted side has no bound of its own on parts, bytes or messages.
- **A link's offer.** Each GET of `href@0` shows the note again and gives it the focus (`host/href/href.mjs:55`), also just after Dismiss.
  A program in a loop takes the keyboard from its user, and an Enter meant for the terminal opens the link. Only a link the page listed can
  open. html@0 and upload@0 have a quiet time of 2 s after a cancel for this.

`docs/browser-boundary.md` does not say whether filling the tab is inside the model, so each reviewer decides again.

## Ways to reconcile
1. **Recommended:** boot text waits as console@0 does (a window of bytes the page has not taken; what is over it is dropped, and the log says
   so); a download posts progress a few times a second at most, and its Worker refuses more
   bytes than the largest filesystem has (16 GiB, snapshot@0's bound); href@0 gets html@0's quiet
   time after Dismiss. One sentence in the boundary document. Page side only: rebuilds no image.
2. Write in the boundary document that a program may fill its own tab, and mend only href@0.

## Done when
- A page without `display@0` that runs `yes` for a minute keeps a bounded memory, measured in both browsers.
- An offer made within 2 s of a Dismiss does not show.
- The boundary document says what holds for a full tab.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
