# tina as a compiled library: the one client of aretha@0, carrying its record; whitney and SDL on it

- STATUS: OPEN
- PRIORITY: 585
- TAGS: tina,aretha,whitney,sdl2,host-modules

## The owner's model (17 December 08:18)

"they use the tina library inside the compiled program ... programs don't need to know anything
about aretha.. they only need whitney". A program uses whitney (or SDL); whitney and SDL's driver
use tina; only tina knows aretha@0's files and records. tina is compiled into the program, so its
object carries the `dolly.host` record `aretha@0` (`DOLLY_HOST_REQUIRE`, `include/dolly/host.h`),
as libdolly-input's client carries `input@0`: every program that opens a window records it without
naming aretha. This answers module-free-bases' measure 11 (no program records aretha@0 today,
because `tina.h` is header-only and nothing compiled carries the record).

## State (17 December 08:42)

feature/tina-library (work/aretha-sdl, 830890c0c: feature/aretha-sdl + fix/seed-module-headers):
steps 1-5 written. tina's archive goes where cc links every client's (/usr/lib/dolly/process), so C
programs need no flag; Mojo links `-Xlinker -ltina`; SDL2 INSTALLs tina as it installs display's and
input's clients. The window-system tests compile tina.c from its fixture (`tinaFlags`).
`tina.test.mjs` also pins Mojo's `_OpenedWindow` to `tina_window` (fails when one changes: checked).
Unbuilt: it needs the next seed's images (aretha-abi.h); test:source not yet run in a full tree.

## Steps

1. `demos/tina/tina.c`: the functions `tina.h` now defines `static inline`, and
   `DOLLY_HOST_REQUIRE(aretha, 0, DOLLY_ARETHA_ABI_DIGEST)` (`aretha-abi.h`, which libdolly-aretha
   installs from fix/seed-module-headers). `tina.h` declares them only. The tina package builds
   `libtina.a` and installs it with the header; a program links `-ltina`.
2. Mojo's tina (`demos/tina/tina/windows.mojo`): the client half calls libtina's functions
   (`external_call`) instead of its own file code, so the Mojo terminal and whitney's window link
   the same object and record aretha@0 too. One implementation of the client; the managers' half
   (reading a space) stays Mojo. Measure first that a Mojo program linking `libtina.a` carries the
   record (`executableHostRequirements` on its Wasm).
3. whitney: `whitney.h` stops including `<dolly/aretha.h>` (its record type comes from tina.h);
   `libwhitney.a` programs link `-ltina`.
4. SDL: feature/aretha-sdl's driver already calls tina's functions; its recipes link `libtina.a`
   (sdl2.pc's `Libs.private`), so every SDL program records aretha@0.
5. `demos/tina/tina.test.mjs` keeps pinning the C and Mojo sides; `demos/tina/README.md` says tina
   is a library programs link.

## Done when

- `grep -rn 'dolly/aretha.h' demos/ --include=*.c --include=*.h --include=*.cpp` finds tina only.
- launcher, bar, whitney's C window test, the Mojo terminal and an SDL program each record
  aretha@0 (read from their Wasm), and their tests pass in both browsers.
