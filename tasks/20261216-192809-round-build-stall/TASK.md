# A build that waits for input stalls a round for hours: zsh asked compinit's question 02:37-04:21

- STATUS: CLOSED
- PRIORITY: 450
- TAGS: build,round,images,core

## What happened (round 16, 17 December)

zsh's recipe runs `zsh -fc 'autoload -Uz compinit && compinit -D …'`. On the round's new kernel
filesystem (kernel/fs.c) a directory a program made was 0777 (fs.c kept the 0777 the process kernel
asks; WasmFS had applied umask 022), so compinit asked "Ignore insecure directories and continue
[y] or abort compinit [n]?" and waited. Nothing answered and nothing timed out: the images stage sat
on it for 1 h 44 min until the heartbeat found the build log idle.

Fixed for the round: fix/round16-source ee59be6fa (fs.c makes a program's files and directories with
the mode asked less 022; test/fixtures/fs-check.c asserts it, code 43), kernel 81c3cb59.

## Left

- Why did fs.c's change reach a round untested on a mode? The fs-check assertion closes that gap.
- A build step that reads its terminal should end, not wait: a build's terminal answers EOF, or a
  step without output for N minutes fails with its last lines. Decide which (the first is a contract
  of the build's terminal; the second a watchdog in scripts/build-system-snapshot.mjs), with a test
  of a recipe that reads its terminal.

## Done (17 December 2026)

The watchdog, fix/build-stall-watchdog: `runSnapshotBuild` samples its build's process tree every
5 s for CPU time as well as memory (`treeUsage`, /proc's utime and stime); `stalled()`
(scripts/image-schedule.mjs) says a build that printed nothing for 20 min and used under a tenth of
one core over them waits for something that will not come; the tree is killed and the image fails
with "IMAGE stalled: no output for N min and almost no CPU (waiting for an answer at its terminal?)"
in its log and the round's. A quiet link or compile keeps a core busy and is not touched. Evidence:
test/image-schedule.test.mjs (idle waiting at a question stalls; a busy quiet step, recent output or
too short a window do not), and the sampler copied into a harness with a 30 s window: a silent
`sleep` child was ended after 40 s with 0.00 s of CPU and its whole tree killed; a spinning one
(55 s of CPU in 60 s) was left running. zsh's case (2 % of a core, 1 h 44 min) would have ended
after 20 min. The other half, a missing test, is fs-check's mode assertion (ee59be6fa).

## A regression, fixed (17 December 2026, 05:48)

The first merge (42d5745c0) declared the time of last output as `output`, which shadowed
`runSnapshotBuild`'s parameter of that name (the snapshot path) in the scope where the build is
spawned: every image build on main failed at once ("Cannot access 'output' before initialization"),
found by the next real build (sendmail's, 05:47). The harness had copied the sampler, not the
function. Fixed in fix/stall-watchdog-shadow (68a105594, merged 0f1c055c6). Round 16's tree runs its
own scripts and never had it. Lesson: a change to the build runner is checked with a real image build,
not only a copy of the changed lines.

## Closed (26 December 2026)

Its work is in v0.1.11 (the merge is in that tag's history).
