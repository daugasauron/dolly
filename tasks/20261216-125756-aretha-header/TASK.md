# libdolly-aretha: one header for aretha@0's protocol (records, ctl lines, the space's files)

- STATUS: CLOSED
- PRIORITY: 585
- TAGS: core,host-modules,packages,aretha,overnight

## State (17 December 2026, 02:19)

Built: libdolly-aretha (header only) on the round's system-build; cher-build, launcher and bar
compile against `<dolly/aretha.h>` and tina.h in Dolly; `<dolly/aretha.h>` and tina.h compile as C
and C++ in a session; nest takes DOLLY_ARETHA_SPACE_VARIABLE from the header (c20db83e5). The kernel
side's assertions against input@0's record hold in the pinned kernel (d7d37196). Image inputs
unchanged (ab25934f…); `--plan` rebuilds no toolchain. The tests: aretha-module's State.
In the round (17 December 04:38): round 16's second run needed another full round (the seeds it built were
not yet a fixed point), so feature/aretha-module is merged into round/seed-10 (62e612891) and its
kernel, with the round's umask fix, is the pinned seed kernel (5a9e56fc, 7980383f4); the third run
(work/night-2026-12-09/round16c.log) rebuilds every image with it and runs every suite. Close on its verdict.
Evidence in work/evidence-2026-12-16/aretha (demos.txt, sdl.txt, core.txt, rerun.txt).

## Why the header is not in the manifest's `headers` yet

`libc/prepare.sh:47` copies every file of `build/include/dolly/` into the seed (the umbrella's
findings), and `build/include/dolly/` is every manifest's `headers`. A header added there tonight
would change the image inputs and rebuild every image. So until the core round
(`tasks/20261216-125756-seed-module-headers`, which then moves it), `aretha.h` is named in the
manifest's `tools`: those files are published at their checkout path for a package's `SOURCE` rows
(`scripts/host-modules.mjs:15`) and are not staged for the seed. The kernel side includes it as
`"aretha.h"`, from its own directory (`Dollyfile-kernel`'s tar takes `host/*/*.h`).

## Steps

1. New `host/aretha/aretha.h`, guarded, C and C++, including only `<stdint.h>` (rule 3: no other
   module's header). It is the one definition of the protocol; its head comment is the text now at
   the top of `host/aretha/kernel.c` (the files of a space, each ctl line, the state line, the
   manager's lines, `scanout`, `/dev/win/space`), which leaves the kernel file. It defines:
   - `DOLLY_ARETHA_ROOT "/dev/win"` and `DOLLY_ARETHA_SPACE_VARIABLE "DOLLY_WINDOWS"`: the root space,
     and the environment variable that names the space a program's windows go to. These two lines
     are the only place the two spellings stay (their rename: `tasks/20261216-125756-aretha-names-sdl`).
   - The record, 128 bytes, laid out as input@0's `dolly_input_event`, with tina's field names:
     ```c
     typedef struct {
       uint32_t type, action, modifiers, flags;
       int32_t x, y;
       uint32_t a; /* A POINTER's contact (0 the mouse); a RESIZE's scale in thousandths (0 unknown). */
       uint32_t b; /* A POINTER's pressure in thousandths (0 unknown). */
       uint16_t key_length, code_length, text_length, zero;
       unsigned char data[88]; /* key, code and text back to back, UTF-8. */
     } dolly_aretha_record;
     ```
     with a static assertion of its size (`_Static_assert` in C, `static_assert` in C++, as
     `host/input/input.h:68-76` does).
   - `enum` constants (hand-written; aretha@0 has no Wasm boundary, so no WAT):
     types `DOLLY_ARETHA_KEY = 1`, `_TEXT = 2`, `_FOCUS = 4`, `_POINTER = 6`, `_SCROLL = 7`,
     `_DROPPED = 11`, `_RESIZE = 12`, `_CLOSE = 64`, `_FRAME = 65`, `_SHOWN = 67` (a comment: 66 and 68
     are retired; an unknown type is ignored); actions `DOLLY_ARETHA_RELEASE = 0`, `_PRESS = 1`,
     `_REPEAT = 2`, `_MOVE = 2`; `DOLLY_ARETHA_PRIMARY = 1` (a POINTER's flags); the modifiers
     `DOLLY_ARETHA_SHIFT = 1`, `_CONTROL = 2`, `_ALT = 4`, `_META = 8`; sizes
     `DOLLY_ARETHA_RECORD_SIZE = 128`, `DOLLY_ARETHA_TITLE_SIZE = 256`, `DOLLY_ARETHA_STATE_SIZE = 344`
     (the longest state line) and the size bounds 1 to 65535.
   Names and meanings are `demos/tina/tina/windows.mojo:19-35`'s; the grammar is the kernel file's.
2. `host/aretha/kernel.c` includes `"aretha.h"` and uses it: `DOLLY_ARETHA_ROOT` in `space_path` and
   `boot`, the title and state sizes in place of its own enum, and `DOLLY_ARETHA_CLOSE` with
   `sizeof(dolly_aretha_record)` in `handle_close` (today `unsigned char close_record[128] = {64}`).
   It also includes `<dolly/input.h>` and asserts at compile time that the record is input@0's:
   equal size, equal `offsetof` of `x`, `a` (`reserved`), `key_length` and `data`, and equal numbers
   for KEY, TEXT, FOCUS, POINTER, SCROLL, DROPPED and RESIZE (`DOLLY_INPUT_EVENT_SURFACE`). That is
   where the shared layout is pinned, once, with no header depending on another.
3. `host/aretha/module.json`: add `"tools": ["aretha.h"]` and `"package": "libdolly-aretha"`.
4. New `Dollyfile-libdolly-aretha`, as `Dollyfile-libdolly-threads` (header only):
   `PACKAGE libdolly-aretha`, `REQUIRES HOST runtime@0`, the same `FROM /Dollyfile-system-build` row,
   `REQUIRES HEADER libc`, `SOURCE /host/aretha/aretha.h SHA /usr/include/dolly/aretha.h`,
   `EXPORTS HEADER aretha /usr/include/dolly/aretha.h`, and a comment saying what it is.
5. The lists a new core package joins: `test/dolly.artifacts.mjs` (`corePrograms`:
   `["libdolly-aretha", "/usr/include/dolly/aretha.h"]`), `README.md:101-107` (the core-image list),
   `config/npm-images.txt` (beside the other `libdolly-` lines), `docs/packages.md` if it lists them.
   `npm run lint:dollyfiles` and `npm run test:source` name any other.
6. Build, in the module task's step 9 order:
   ```sh
   npm run build:runtime                          # the same image inputs as before any edit
   npm run test:source
   DOLLY_BUILD_IMAGES=kernel,libdolly-aretha npm run image
   node scripts/pin-seed-kernel.mjs
   npm run build:runtime                          # the same image inputs
   npm run test:artifacts
   ```
   Commit the pins the builds wrote (`Dollyfile-kernel`, `Dollyfile-libdolly-aretha`,
   `config/source-pins.sh`).

## Verify

- The module task's tests (the kernel is the same build).
- The package: in a `system` session with `libdolly-aretha` installed, a C file that includes
  `<dolly/aretha.h>` alone compiles as C and as C++ (`cc -c`, `c++ -c`).
- `ls build/seed-include/dolly build/libc-source/dolly-include/dolly | grep aretha` prints nothing.

## After the round (with seed-module-headers)

The header's move is made on fix/seed-module-headers (17 December): aretha.h and aretha-abi.h are the
manifest's `headers`; DOLLY_ARETHA_ABI_DIGEST exists. The record below is what is left.

No program records aretha@0 today: a record (`DOLLY_HOST_REQUIRE(aretha, 0,
DOLLY_ARETHA_ABI_DIGEST)`, include/dolly/host.h) needs the module's ABI digest, which
`scripts/generate-abi-constants.mjs` makes from the manifest's `headers`, and aretha.h is in `tools`
until the round. Once it is in `headers`, tina's C side records it (one `.c` of a small client
library, as clipboard's `client.c` does; a record in a header would repeat in every unit), so an
image of /dev/win clients declares aretha@0 because its programs do (module-free-bases, measure 11).

How a record reaches a program (programs/compiler.cpp `host_client_libraries`): cc links every
`libdolly-*.a` of /usr/lib/dolly/process, and the linker pulls only the members a program
references, so a program records exactly the modules it calls. A member that holds only the
record is never pulled, and tina.h is all static inline, so it references none. Two shapes, to
choose with the umbrella's Names (tina is aretha's one client):
- tina's C functions become aretha@0's client (host/aretha/client.c, the manifest's `client`,
  built into libdolly-aretha.a with the record), and tina.h declares them; or
- tina.h stays inline and `tina_window_open` calls one small function of the archive whose member
  holds the record.
The first matches every other module's shape (a header and a client in the module's directory).

## Done when

`<dolly/aretha.h>` is installed by `libdolly-aretha` and by nothing else; the kernel side compiles
against it and against input@0's header with the assertions; the image inputs are unchanged; no
existing image is rebuilt (`npm run image -- cher --plan`, `-- llvm-cc --plan`).

## Closed (18 December 2026, 05:00)

In the core round of 16 December, whose verdict passed on 8167f3756 (04:59): libdolly-aretha installs
`<dolly/aretha.h>`; cher-build, whitney, imgui-whitney and ladybird-whitney build against it. Merged
into main --no-ff (ede63fca2). The image inputs and `--plan` evidence: above.
