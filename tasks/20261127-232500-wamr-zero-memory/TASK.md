# WAMR on Dolly: a module's linear memory may start with stale bytes

- STATUS: OPEN
- PRIORITY: 180
- TAGS: bug,javascript,zig,wamr

Dolly's WAMR platform (`programs/zig/wamr-platform.c`, Janis's WebAssembly and zig1's bootstrap)
makes `os_mmap` `malloc` and `os_mremap` `realloc`. WAMR takes `os_mmap`'s bytes for a module's linear
memory and `os_mremap`'s new ones for `memory.grow`'s pages, as zero, as a mapping's are; malloc's may
be an earlier allocation's. Seen in round 019k's suites, Chromium: the javascript test's webAssembly
case filled 3 bytes with `memory.fill` and read back [0,65,65,65,65] where Node read [0,65,65,65,0];
other rounds' runs did not show it.

The fix (`fix/wamr-zero` `ea7fd927d`: `calloc`, and the grown tail set to zero) changes zig-build's
sources, and through Zig's display library every image: a full rebuild, which the disk could not hold
beside the serve trees on 27 November. It goes with the next full rebuild (a seed round).

## Done when

Janis's and zig1's WAMR get zeroed memory (the fix merged and built), and the javascript test passes
in both browsers in that round.
