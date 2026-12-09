# Zig names the platform Dolly: an OS tag and its libc layouts

- STATUS: CLOSED
- PRIORITY: 110
- TAGS: libc,arch-06,zig

From the design of Dolly's own libc (`tasks/20261201-093700-arch-06`,
`work/libc-evidence/DESIGN.md` 2.4).

## What it is

Zig builds for `wasm64-emscripten` and hands the link to `cc` (`demos/zig/README.md`: "an
exception kept by choice"). Its standard library has no Dolly target: the `.emscripten` cases
that `config/zig-0.17.0-dolly-native.patch` and `demos/zig/zig-0.17.0-dolly-llvm.patch` add say
what Dolly's libc answers, and `zig-llvm` ships Emscripten's headers
(`dist/static/zig-llvm/emscripten-headers.tar`, `config/upstreams.json`). The libc design removes
Emscripten from what programs link; Zig then still calls the platform Emscripten.

## State, 2 December 2026

Not started. It waits for arch-06's round 1. Within arch-06 Zig only follows the libc's
layouts (`struct stat` and the types of DESIGN.md 2.2 in the `.emscripten` cases) and takes the
libc's headers from the image instead of Emscripten's archive.

## What is left

- An OS tag `dolly` in Zig's target (`std.Target.Os.Tag`), its LLVM triple
  `wasm64-unknown-dolly`, and `std.c` and `std.posix` cases for it in place of the
  `.emscripten` ones the patches add.
- The Ghostty kernel plugin is Zig compiled for the kernel's libc, which stays Emscripten's:
  it keeps its target.

## Done when

`zig targets` in the `zig-llvm` image lists `wasm64-dolly`, no patch of Zig adds an
`.emscripten` case for Dolly's behaviour, and the Zig demos' tests pass.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 2 December. An audit finding not taken up.
