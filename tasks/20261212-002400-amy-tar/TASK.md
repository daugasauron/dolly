# Round 11h: amy's tar case failed; sbase's tar read a block from a pipe in one read

- STATUS: CLOSED
- PRIORITY: 300
- TAGS: bug,packages,tests,0.1.11

## State (12 December 2026)

Fixed on `fix/amy-tar` (off main). Shown in Dolly before and after under load. amy-browser
passed 10 of 10 in each browser on round 11h's images with the fix. Left: merge it into the
next round's batch (its seed stage repins), and close when that round's amy-browser passes.

## Failure

Round 11h's suites stage (night-1201, round/seed-10 at d58794f11) failed
`demos/tools/test/amy-browser.mjs` in Chromium. The tar case (`demos/tools/test/amy-cases.json`,
the `&&` chain after `amy install tar`) exited 1 where 0 was expected. Rounds 11a to 11g passed it.
In 11h the machine was loaded (load about 18 on 16 threads).

## Cause

The failing step was `tar -tjf in.tbz | grep -qx in/link`. sbase's tar reads each 512-byte block
with one `read()` (`eread` in tar.c). `skipblk` and `xt` count every read as a whole block. A pipe
gives what its writer has written so far. `bzip2 -d` writes 5000 bytes at a time: bzip2.c's
`obuf[5000]`, and musl's `BUFSIZ` of 1024 sends the fwrite straight to write(). 5000 is 9 blocks
and 392 bytes. When tar's reads catch up with bzip2 at that boundary, tar takes 392 bytes as a
block and is out of step from then on. It stops with "malformed tar archive: incorrect checksum",
or ends the listing early without an error. Either way `in/link` is never printed. gzip (64 KiB
reads) and xz (8 KiB) write whole blocks. Unloaded, bzip2 writes its next part first: none of 20
runs per tool gave a short 512-byte read (dd). Upstream sbase reads the same way still (checked
12 December). Dolly's pipes are right: Linux's pipes give the same short reads. Native sbase tar on
Linux, given the archive as 5000 bytes, a pause and the rest, lists it without `in/link` and
exits 0.

## Reproduction

`tar-loop.mjs` (work/evidence-2026-12-12/amy-tar/scripts/, with the other scripts) runs the
case's steps one by one in default sessions with the tar package. It logs each step's failures and tar's stderr. Each
session also tries a forced split, `slop -c 'dd if=in.tar bs=5000 count=1 2> /dev/null; sleep 1;
tail -c +5001 in.tar' | tar -tf - | grep -qx in/link`. sbase's `head` has no `-c`, so the split
uses dd. The first runs used `head -c`; their split result means nothing. `run-loop.sh OUT 4 20`
runs Chromium and Firefox at once, 4 sessions each, 1000 iterations a session, on CPUs 8-15.

## Fix

`demos/tools/sbase-tar-whole-blocks.patch`: `eread` reads until the block is whole or the input
ends. The amy case gains the forced split as a step of its own. It fails without the patch
whatever the load.

Rebuilds: the tar package, and through Dollyfile-tar's pin about 100 images. The pin sits in
x11-libs, pixman, xcb-util, xkeyboard-config, glib, libepoxy and gtk-build, so the X11 and GTK
stacks and everything that uses them rebuild.

## Evidence

work/evidence-2026-12-12/amy-tar/:

- `native-split-pipe.txt`
- `before-loaded/` (round 11h's images): step 9 failed 522 of 8000 iterations (55 to 84 a
  session), every other step 0. Eight sessions shared CPUs 8-15, beside other tests on 0-7.
- `short-reads.log`
- `build-tar.log`: the targeted build in work/amy-tar-build (build/amy-tar = d58794f11 + the fix);
  only tar rebuilt.
- `split-check/`: the forced split (dd) failed on round 11h's tar in Chromium and Firefox
  ("invalid checksum") and passed on the fixed tar in both.
- `after-loaded/` (the fixed tar, same load): 0 failures of 8000 on every step.
- `amy-check/`: amy-browser with the new step passed once in each browser (71 s, 86 s).
- `amy-10x/`: amy-browser 10 of 10 in Chromium (50.2 to 50.8 s) and Firefox (59.1 to 60.8 s),
  each run both browsers, 09:44 to 10:03 with the machine quiet (load about 1).

## Closed, 13 December 2026

Round 11m (e2a047a0a, merged into main as 288974750) passed every stage; its suites ran demos/tools/test/amy-browser.mjs with the whole-blocks tar (exit 0, 166 s).
