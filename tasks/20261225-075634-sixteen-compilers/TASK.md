# Sixteen compilers need more than 56 processes

- STATUS: OPEN
- PRIORITY: 260
- TAGS: kernel,processes,round

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

Agent 02, 25 December, 07:52. For the round's kernel (R3).

`DOLLY_KERNEL_PROCESS_LIMIT` is 56, in `round/kernel/process-kernel.h` too. With the browser's processor count, `make -j$(nproc)` is `-j16` on this PC.

Measured in the present Dolly, in a copy of `rise` told that there are 16 processors:
- `make -j16` of Git failed after 6.4 s, 16 of 425 done; of Lua after 3.8 s. "dolly: compiler process failed; retrying 2/3", "3/3", then Error 126.
- The most processes I saw at once was 53, in 60 samples of `/proc/processes`, taken in a build that then failed; the peak may be higher. 39 of them were the compiles'.
- A compile is two processes (`cc` and the `cc --dolly-toolchain` it starts), three under `seen`. The rest of that desktop was 14, with the sampling's own two.

Not measured: that the limit is what refused them (the driver does not print the error), and a plain `make -j16` without `seen`: 32 for the compiles, more where make starts a shell for each.

What would help: a limit that follows the processor count, or one large enough not to be met first; and the driver naming the error when a start is refused.
Until then `rise` starts at most 12 compilers.

### Measured, and decided (R3 and the coordinator, 25 December)

300 small C files, one run each, on round/core's kernel. Chrome: `make -j16` 10.3 s against 26.8 s with `-j4`; `ninja -j18`, its default with 16 processors, failed at 17
of 300. Firefox: `make -j16` 18.6 s; ninja finished only because `cc` tried again. The kernel's table of 56 refuses with EAGAIN; the page's 5 s of waiting never begins,
since it counts Workers and not ended processes that nobody has collected. 56 comes from Chrome's 62 memories a page: a larger table would only move the refusal.

- In this round, on the page's side: a spawn refused for a full table waits for a place; `nproc` is bounded by the places divided by the three processes of a job.
- Next core round: `cc` becomes the compiler, and the shell its last command: one process a job instead of three. Then the bound falls.
