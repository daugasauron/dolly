# No program can be told which files others open, read or write

- STATUS: OPEN
- PRIORITY: 200
- TAGS: kernel,agent-experience,unlock

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** `swarm/sweep` shows a folder as a city of its files. It lights each file its own search reads. It should light, just as truly, what others do: an agent at work, a
compiler and its headers, `git status`. Nothing in Dolly tells a program that another opened, read, wrote or made a file. The only way is to ask for the state of every file again and again; that finds
what was written, never what was read, nor by whom.

**Measured** (24 December)
- Linux, warm: asking after the time of all 100,560 files of the city takes 0.23 s (`find FOLDER -type f -newermt DATE`), so a program that looks four times a second uses one core whole and is a quarter
  of a second late. The same in Dolly: not measured yet; it follows with the city's first run.
- In 99,642 different shell calls of coding agents here: 317 hold `lsof` or `fuser`, 212 `find -newer`, `-newermt` or `-mmin`, 24 `strace`, 5 `inotifywait`, `entr` or a `--watch`.

**Where.** `libc/omit.txt` lines 24 and 25 leave inotify out. The kernel knows the moment: every file a process opens comes through one function (`kernel/process-kernel.c`, around line 2333, `openat`), with the
process and the way it is opened. It already counts changes for a save (`changed`, line 154), but only as a number, and only the host reads it (`dolly_kernel_changes`).

**What it would unlock.**
- An agent's work seen as it happens, in the city or in any other picture, whatever the agent is: today each agent would need a hook of its own.
- What a build really read: which headers, which sources; a cache or a Dollyfile that knows its inputs.
- Watching editors, development servers and test runners (`tsc --watch`, Vite, `entr`, watchexec), which today must poll or fail.
- "Which program changed this file?", a question with no answer now.

**Ways to do it**
1. A file as `/proc/processes` is one: whoever opens it gets a pipe, and from then on a line for each file another process opens: `PID r|w|n PATH`; `n` for one made. A read costs one line an open, not one a read. When
   the pipe is full the kernel counts and says `lost N`; it must never wait for the watcher. It changes the kernel (and what the contract says of `/proc`), no import, no host module; the kernel is in the seed.
2. inotify, whose three calls musl has already. Upstream programs would then work unchanged (Node's `fs.watch`, GLib, Qt), but it watches folder by folder (thousands here), says nothing of who, and
   needs more of the kernel: a descriptor kind and a table of watches.

The first answers this demo, the second answers ported programs. All programs of a session share its files already, so neither tells one anything it could not read; what is new is what the others are doing.

**How to know it's done.** One program watches while another runs `cat a/b.txt` and a third `echo x > c.txt`: it gets two lines, with their process numbers, within a frame (16 ms). While a compile opens 1,000 files it
is at most 2 % slower than unwatched, and with a watcher that never reads it still ends.
