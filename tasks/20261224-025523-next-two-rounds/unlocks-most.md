# What would unlock most: ten needs, best first

25 December 2026, 05:03. From all files in `needs/` and their tasks. Each was looked up in main's code (c60a8a39a): all ten still hold there. That is reading; nothing was run again.
"Demos" counts those the texts or recipes name. The order is my judgement: how many met it, how much it costs them, how cheap the mend is.

| | What a program can't do today | Demos that met it | Where the mend is | Task |
| --- | --- | --- | --- | --- |
| 1 | A Mojo program can't draw large pictures on the graphics card at full speed: its two measured kernels run 12 and 42 times faster once rewritten with plain ifs and loops | 15 carry the rewriting step in their recipe; 2 were measured (house, city of files) | Mojo's compiler package | 20261224-101135-wgsl-loop-of-blocks |
| 2 | A program can't use the card without standing in one queue with all others: the house stood still 2 to 6 s while a kernel was compiled | 5: house, engine, hall, glass over gorge, Pi's window | host module gpu@0, page side | 20261225-022602-a-compile-holds-every-program |
| 3 | A program that follows the page's size can't stay alive on an upright phone at scale 3: the page names a height the card's module refuses | 10: 4 ended, 6 had the same lines and were mended first; cher itself once before | host module input@0, page side, a few lines | 20261224-141413-resize-above-the-largest-frame |
| 4 | A program that makes sound as it goes can't keep it from crackling without about 80 lines of its own | 9: 7 carry the same `speaker.c`; hall and drumhead met it too | host module audio@0, page side; or that file as a library | 20261224-111837-sound-queue |
| 5 | A window can't trust the first touch on a phone: a row of buttons comes and the picture moves under the finger | 6: composer, moby, find the formula, cutout, sing a glass, world | cher, one place; a smaller part in input@0's page side | 20261224-022537-first-tap-on-a-phone |
| 6 | A program can't ask the card small questions, or send thousands of small draws, at a web page's pace: reading back is about 4 times slower in Chrome, many draws about 3 times | 4: hardware, the Abbey (Godot), thought, hall | gpu@0, page side; a first try is on `swarm/fast-gpu-transfer`, its last Firefox test failed | 20261224-020028-gpu-round-trip |
| 7 | A window can't get a second finger: no zoom, no turning, no jumping while running | 3: gingerbread house, candle pyramid, winnable | cher and its phone shell | 20261224-142706-one-finger-in-a-window |
| 8 | A program written in Mojo can't have threads: a search or the sound has to wait for the picture | 3: city of files, gravity, gong | Mojo's package; how much of it is not tried | 20261224-094517-mojo-threads |
| 9 | Threads can't give way to each other, and every program is told "four processors": 16 threads were 6 times slower than 4, and most programs never try more than 4 | 2: falling tower, hardware | **core**: libc, and the kernel for the count | 20261224-023528-threads-that-wait-by-spinning |
| 10 | The ninth program at a time can't have the card, and is told only that it failed | 1: house | **core**: kernel | 20261225-045933-eight-programs-on-the-card |

**In short:** eight of the ten need no core round. Numbers 2 to 6 are mostly page side and rebuild no image; 1 and 8 rebuild what Mojo builds, so do them together; 5 and 7 are one piece of work in cher.

## One core round

- **Together: 9 and 10.** In 9 the yield comes first, measured in one program; the processor count goes in only if that helps, and telling it is the owner's decision.
- **With them, from below the ten:** motion@0 (20261224-020040, the owner said yes), how full a pipe is and who waits (20261225-005614), a process's start time (20261224-020038).
- All but number 10 are already in the plan of 20261224-025523-next-two-rounds (`core-round.md`). Number 10 is newer and has to be added.

## Duplicates: one task each (merged on 25 December, 05:04)

| Keep | Put into it | Why |
| --- | --- | --- |
| 20261224-142706-one-finger-in-a-window | 20261224-021913-second-finger-lost-in-windows | the same lines in cher; the second also names the phone shell and SDL |
| 20261224-022537-first-tap-on-a-phone | 20261224-151833-fingers-under-cher | the same row of buttons |
| 20261225-015038-programs-wait-for-each-other-on-the-card | 20261222-095837-gpu-batches-wait-for-another-scope | the same queue; the older one has the case of Pi's window |
| 20261224-031606-long-text-is-cut | 20261224-133124-keys-ring | the same 256 places, one mend on the page |
| 20261225-005614-a-pipe-from-outside | 20261224-021901-fionread, 20261224-020039-seeing-pipes | the same record in the kernel. "Whose window is it" stays a task of its own |
| 20261224-021853-driver-is-a-hand-list | 20261224-094518-cc-refuses-what-clang-takes | the same list of options |

Related, but not the same: number 2's compile and 20261225-015038 share a queue. One change may settle both, but ending the second's wait showed no gain in speed, so it is no reason for the work.

## Struck or to be corrected in the texts

- **first-tap-on-a-phone** says the page shows its row while the finger is still down. In main the page waits until it lifts (`host/input/input.mjs`, `pointerSeen`); cher does not (`demos/cher/cher.mojo:333`). Its second way is therefore done for the page and open for cher.
- **sound-queue** says three demos carry `speaker.c`; the recipes now show seven.

Just below the ten: a refused shader's message never reaches its program (20261224-232904, glass and glass-harp), 40 s to an image of one's own (20261224-023449, composer), long text cut at about 130 characters (20261224-031606, agents' city and house).
