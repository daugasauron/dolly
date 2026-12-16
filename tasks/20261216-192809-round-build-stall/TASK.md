# A build that waits for input stalls a round for hours: zsh asked compinit's question 02:37-04:21

- STATUS: OPEN
- PRIORITY: 450
- TAGS: build,round,images,core

## What happened (round 16, 17 December)

zsh's recipe runs `zsh -fc 'autoload -Uz compinit && compinit -D …'`. On the round's new kernel
filesystem (kernel/fs.c) a directory a program made was 0777 (fs.c kept the 0777 the process kernel
asks; WasmFS had applied umask 022), so compinit asked "Ignore insecure directories and continue
[y] or abort compinit [n]?" and waited. Nothing answered and nothing timed out: the images stage sat
on it for 1 h 44 min until the heartbeat found the build log idle, and the round lost its slot.

Fixed for the round: fix/round16-source ee59be6fa (fs.c makes a program's files and directories with
the mode asked less 022; test/fixtures/fs-check.c asserts it, code 43), kernel 81c3cb59.

## Left

- Why did fs.c's change reach a round untested on a mode? The fs-check assertion closes that gap.
- A build step that reads its terminal should end, not wait: a build's terminal answers EOF, or a
  step without output for N minutes fails with its last lines. Decide which (the first is a contract
  of the build's terminal; the second a watchdog in scripts/build-system-snapshot.mjs), with a test
  of a recipe that reads its terminal.
