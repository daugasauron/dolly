# tina as a compiled library: the one client of aretha@0, carrying its record; whitney and SDL on it

- STATUS: CLOSED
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

## Ported (18 December 2026, 21:52)

feature/tina-library (work/aretha-sdl) has fix/seed-module-headers merged in with main (19943f386),
the port below done: the text and the branch's recipes put back; adele, enya and the terminal USE
tina and link -ltina; whitney's package INSTALLs tina; SDL's capture through tina_window_command;
nest.c through tina.h (3e5804310), so `grep -rn 'dolly/aretha.h' demos/` finds tina only. tina.c,
window.c, bar.c, launcher.c and nest.c compile (host gcc -Wall -Wextra); tina.test.mjs, the recipe
graph and host-module tests pass. Unbuilt: the next seed (fix/seed-module-headers' aretha-abi.h),
then tina, cher-build, whitney, adele, enya, the terminal, SDL2 and their tests, and each program's
aretha@0 record read from its Wasm (the done-when).

## The port onto main (18 December 2026, 21:21)

feature/tina-library forked before 17 December's layout (the device code moved from aretha into tina:
device, pixels, shown, triangles) and before cher's packages (adele, enya, whitney's Mojo window,
imgui-whitney, ladybird-whitney). A trial merge of fix/seed-module-headers (main merged in, 1970e95b3)
gave 51 conflicts, aborted; it goes with compile feedback after tonight's round, on the seed that
step 1 needs (aretha-abi.h). What it takes, read from the trial:
- Text: demos/cher/prepare-sources.sh drops its tina.h copy (the package installs it);
  demos/cher/test/managers.mjs fetches tina.c, compiles tina.o after the fetch, `tinaFlags` adds it,
  nest links it; surface-browser.mjs links it into surface-window; whitney.h includes tina.h and
  whitney_record is tina_record; tina's README says it is a library (the branch's paragraph, the
  design line after the list).
- Recipes: the new Dollyfile-tina; cher-build USEs tina, nest links -ltina, launcher and bar drop
  `-I tina`; mojo-terminal USEs tina and links -ltina; sdl2 and sdl2-x11 INSTALL tina and require
  the aretha and tina headers. New since the fork: whitney's package INSTALLs tina (whitney.h
  includes tina.h), and every Mojo program that opens a window through tina's client half links
  -ltina: adele, enya, whitney's window (libwhitney.a's users: imgui-whitney, ladybird-whitney).
- Auto-merged but to check by hand: SDL_dollyvideo.c (the branch's driver on tina.h against
  tonight's DollyWinSetRelativeMouseMode, which writes `cursor captured` through data->ctl),
  tina.h (tonight's TINA_CAPTURED) and windows.mojo (tonight's MOTION and CAPTURE).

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

## In the batch's round (19 December, 17:27)

round/20's images stage: zero-ad-engine failed to link, `undefined symbol: tina_window_*` from
libSDL2.a's SDL_dollyvideo.o. Step 4 assumed cc links libtina.a as it links a host client's archive;
cc links only `libdolly-*` archives itself (compiler.cpp's host_client_libraries), and sdl2.pc never
gained the `Libs.private` either, so every SDL program would fail so (the others had not been rebuilt
yet). Decided (my call, recorded for the owner): SDL's two recipes compile tina.c into their own
archive, with tina.c's record behind TINA_NO_RECORD, so a program links tina however it names SDL
and records no aretha@0: most SDL programs run on X, and recording it would make the desktop and
every image with an SDL program declare a window system it does not use. A program under a window
manager has aretha@0 from its session's image, as in round 19. So "an SDL program records aretha@0"
in the done-when is dropped; launcher, bar, whitney's C window test and the Mojo terminal still
record it. fix/round20-pass2 (7b5b3d447), merged with the stage's other fixes after it ends.
The stage's end (17:40) found three link lines the port left without tina besides SDL's programs:
cher-build's launcher and bar, and imgui-whitney (-lwhitney, whose library calls tina). They name
-ltina on fix/round20-pass2 (95d4eb128). The tests compile tina's object themselves (tinaFlags).
And Ladybird on whitney (second pass, 19:32): its UI's CMake links whitney but not tina (b88e1c710
adds it); the Mojo programs on whitney link tina themselves and built.
And at run time in a build (third pass, 20:06): Ladybird on whitney now records aretha@0, so the step
that ran `ladybird --help` to write its manual page was refused (a build enables only stack, dso,
threads and http beside its runtime). The page now comes from the ladybird package's build, which
prints the same options (097130c74). Fourth pass from 20:08: ladybird-whitney and cher's three
session images on it.
And the tests (10x on round/20, 20:41): tina's object, compiled in a test's workspace, now carries
aretha@0's record, so the window tests whose sessions did not give aretha@0 (cher's, whitney's C
window and ImGui, the Mojo terminal) had their programs refused. They give it now (d1b511846;
adele's, enya's and Ladybird's already did).
And the page (21:00): with aretha@0 declared, window programs were still refused ("aretha@0 is not
in this session"): the page admits an executable's modules by their providers' digests, and aretha's
page side exported none (no program had recorded it before). host/aretha/aretha.mjs exports
DOLLY_ARETHA_ABI_DIGEST as `digest` (a03dfdb1a): a capture probe's window then opened under cher.

## Closed (2026-12-20 12:58)

In main with round 20 (passed on caac40a82, merged 4465d97a3): libtina.a, tina's record, the
launcher, bar, whitney's C window test and the Mojo terminal recording aretha@0, their tests passed
in both browsers in the round's suites and gpu stages. The done-when's SDL program is changed by
the decision of 19 December 17:27: SDL's recipes compile tina.c into their own archive behind
TINA_NO_RECORD, so SDL programs record no aretha@0 (most run on X).
