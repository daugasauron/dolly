# Modules that scale: the rules for 100 host modules, aretha@0 the first made by them

- STATUS: CLOSED
- PRIORITY: 610
- TAGS: core,modules,host-modules,architecture

## State (16 December 2026, 22:03)

The umbrella. A second read of round/seed-10 (work/night-1201) and feature/cher-day (work/laneb-win)
checked the first review and corrected it (Findings). Nothing is changed in code yet. The work is in
these tasks, in this order:

| Order | Task | What | Rebuilds |
| --- | --- | --- | --- |
| tonight 1 | `tasks/20261216-125756-aretha-module` | aretha@0: `kernel/windows.c` becomes `host/aretha/kernel.c` behind two generic hooks | the kernel image |
| tonight 2 | `tasks/20261216-125756-aretha-header` | `<dolly/aretha.h>`, package `libdolly-aretha`: the protocol's one definition | the kernel image (same build as 1), one new package |
| tonight 3 | `tasks/20261216-125756-tina-h` | `tina.h` over it; launcher, bar, whitney.h on it; Mojo's tina pinned to it | cher-build, mojo-terminal, cher, cher-phone, terminal |
| next core round | `tasks/20261216-125756-module-free-bases` | the investigation: base and toolchain images free of modules | everything, once |
| next core round | `tasks/20261216-125756-seed-module-headers` | the seed holds only the headers it compiles against | everything (the same round) |
| with SDL2's next rebuild | `tasks/20261216-125756-aretha-names-sdl` | SDL2's driver on the header, nested spaces, `/dev/aretha` and `ARETHA_SPACE` | sdl2 and what links it |
| after tonight 3 | `tasks/20261216-125756-whitney-one-text` | one palette, one glyph path | cher-build |

Left for this task itself: `docs/host-modules.md` holds the rules below (a first version with tonight
1, the final one after the core round), and the three open questions at the end are answered.

## The owner (16 December 2026)

"The goal isn't to shrink stuff, the goal is that the system is modular. Now there are like 10 modules
it should support 100. I want to do things correctly." "Some of the main points here is that for
example mojo, llvm, python etc do not need a display to compile the artifact, so they should be able
to remain exactly the same even if the new/old display host modules are changed, avoiding A LOT of
rebuild dependencies." display@0 (the console's canvas, X11's path through Xsdl) must not break.
The window system leaves the kernel proper and is a host module: "The name should absolutely NOT be
windows. This is aretha." Earlier: "tina should be used to reconcile heavily across all of them. Then
they are just the implementation. Of course tina should only contain library functions/structures
that make sense to have in a library and nothing super specific." The base-image step is "a large
high priority investigation task. That will be one of the most crucial items, getting this right is
the fundamental point of this whole project."

## Findings (round/seed-10 at b824d9292; checked, with what the first review had wrong)

- An image's identity is the seed (`dist/dolly.data`), the process-side contracts, the kernel-plugin
  and image contracts (`scripts/write-build-id.mjs:12-14`), its recipe closure and host requirements.
  `dolly.wasm` and the page are not inputs. Correct.
- WRONG in the review: "a packaged module's headers are kept out of the seed". `scripts/build.sh:45-53`
  keeps them out of `/usr/include/dolly` only. `libc/prepare.sh:47` copies every header of
  `build/include/dolly/` into the libc source tree, which the seed holds whole as `/usr/src/libc`
  (`build.sh:131`): work/night-1201's `dist/dolly.data` has 40 files under
  `/usr/src/libc/dolly-include/dolly/`, `display.h`, `input.h` and `gpu.h` among them. So today an
  edit to ANY module header, or a new header in a manifest's `headers`, changes the seed and rebuilds
  every image. That is the largest rebuild dependency of all and the first review missed it
  (`tasks/20261216-125756-seed-module-headers`). Tonight's header therefore stays out of `headers`.
- `npm run build:runtime` does not compile the kernel: it serves the pinned one
  (`DOLLY_SEED_KERNEL_*`, `config/source-pins.sh`). A kernel change is `npm run image -- kernel`
  (`Dollyfile-kernel`, whose `kernel.tar` takes `kernel/*.c`, `host/*/*.h` and each manifest's
  `kernel` files: `scripts/prepare-image-sources.sh:82-93`), then `node scripts/pin-seed-kernel.mjs`,
  then `build:runtime` again. No image reads the kernel image.
- The kernel proper names a module in four places: `kernel/process-kernel.c:242` (`dolly_windows_boot`),
  `:254` (`dolly_window_open`), `kernel/process-kernel.h:181-182` and `:185-186` (display's scanout);
  `host/runtime/module.json:14` lists `windows.c`. Correct. `dolly_snapshot_*` in `kernel/` is the
  runtime's own image restore (`kernel/system-snapshot.c`), not a call into snapshot@0.
- The generic module struct has the terminal's two fields (`process-kernel.h:41-42`), read by
  `kernel/dolly.c:92-149`. Correct; it goes with the core round.
- A manifest's `host` is not optional: the registry (`host/modules.mjs:15`), the routes
  (`scripts/generate-routes.mjs:53`), the npm packager (`scripts/package-npm.mjs:93,108`) and
  `test/host-modules.test.mjs:123` all read it. A module without a page side has a file that exports
  nothing.
- Counts, all correct: 358 recipes; 77 are `FROM` system-tools (47) or system (30); `REQUIRES HOST
  display@0` on 113 and input@0 on 112, of which 54 are packages with no `ENTRY`; 32 recipes take
  `Dollyfile-display`, 23 take `libdolly-display`. Not in the review: `Dollyfile-display` also holds
  `/etc/termcap`, which 8 recipes name.
- The protocol's copies: `host/input/input.h` (`dolly_input_event`), `demos/tina/tina/windows.mojo`
  (`Record` and the types), `demos/whitney/whitney.h` (`whitney_record`), `demos/cher/win.h` (64, 65,
  67), `demos/sdl2/SDL_dollyvideo.c:432` (its enum, the retired `WIN_EVENT_BACK = 66`) and `:458-464`
  (the literal `/dev/win/new`, though `:631` reads `DOLLY_WINDOWS`: an SDL window ignores a nested
  space). Correct. `launcher.c` and `bar.c` have no copy of type 12: they use input.h's
  `DOLLY_INPUT_EVENT_SURFACE` where tina says RESIZE. `demos/cher/desk.mojo` and `shell.mojo` (their `space` argument)
  default to the literal `/dev/win`. `docs/display.md:62-94` does not describe `/dev/win/space`.
- Where the code is: main has none of the Mojo stack. round/seed-10 has it without
  feature/cher-day's two commits (0e436b34c, 1d25b5baa: workspaces, `bar.c`, `wm.keys`).

## The rules

1. `kernel/` names no module. A module's kernel side is `host/NAME/kernel.c`, reached only through
   its entry in the generated table (`scripts/host-modules.mjs`, `dolly_NAME_kernel`): `call`,
   `release`, `mailbox`, `device`, `device_file` with `open_device`, and from tonight `boot` and
   `open_node`. A new need is a new generic hook, never a call by name.
2. A module's kernel side calls another module's only through a header that module's manifest names
   in `files` (`host/display/scanout.h`), and names the module in its `dependencies`.
3. A module's public header includes no other module's header. Where two share a layout (aretha's
   record is input@0's), the dependent's kernel side asserts them equal at compile time.
4. Every module with a C API has a package, `libdolly-NAME`, with its headers and client. After the
   core round the seed holds the runtime's headers and those the seed itself compiles against, no
   other.
5. Base and toolchain images install no module package and declare no module their own programs do
   not use. An image installs a module's package where it compiles against it, and declares
   `REQUIRES HOST NAME@0` where its programs use the module (the investigation decides the exact
   line for a terminal).
6. A process contract (an input of every image's build ID) or a `ccExports` list (in the seed) is
   added only by a core decision. Today: threads, dso, stack.
7. A module's name is its own wherever it is an identifier: directory, manifest, header, package,
   C prefix (`dolly_NAME_`, `DOLLY_NAME_`), its node in `/dev` and its environment variable.
8. A module that adds no browser authority (no import, no page code, no mailbox) says so in
   `docs/browser-boundary.md`; its `host` file exports nothing.
9. A module's page side rebuilds nothing, its kernel side rebuilds the kernel image, its header
   rebuilds the images that install its package. A change that rebuilds more is a defect of these
   rules; check with `npm run build:runtime` (the same `image inputs`) and
   `npm run image -- IMAGE --plan`.

## Names (decided)

aretha is Dolly's display system, one name for one thing in three places:
- **aretha@0**, the host module (`host/aretha/`): windows as files. Its kernel side keeps what a
  window is; its header `<dolly/aretha.h>` (package `libdolly-aretha`) is the protocol.
- **aretha**, the Mojo library (`demos/aretha/aretha`): the pixels of aretha@0's windows put together
  for a screen, on the CPU or the GPU. It stays under `demos/` because building it takes Mojo
  (AGENTS.md: the core never depends on `demos/`).
- **tina** is Dolly's library for programs: the one client of Dolly's files and modules, in C
  (`tina.h`) and in Mojo (`tina/`), the two mirrors of each other. Nothing but tina opens a path of
  aretha@0's or defines its record. It holds library functions and structures only.
- **whitney** is what apps draw with (a window, draws, text, a C ABI), on tina and aretha.
- **cher** is the managers and their programs (wm, solo, phone-shell, nest, launcher, bar), on tina,
  aretha and whitney.

"win" and "windows" as names go, in two steps, because of what each rebuilds:
- Tonight, everything that rebuilds only the kernel or the cher images: the module, its directory,
  its kernel symbols, the header, the package, the C prefix, `demos/cher/win.h` (deleted).
- With SDL2's next rebuild (`tasks/20261216-125756-aretha-names-sdl`): `/dev/win` becomes
  `/dev/aretha` and `DOLLY_WINDOWS` becomes `ARETHA_SPACE`, and `demos/tina/tina/windows.mojo` becomes
  `aretha.mojo`. Reason for waiting: SDL2's driver has `/dev/win/new` and `DOLLY_WINDOWS` compiled into
  every SDL image (the X server among them); renaming tonight would break every SDL window under cher
  until sdl2 and all that links it are rebuilt. After tonight the two spellings are in one header
  (`DOLLY_ARETHA_ROOT`, `DOLLY_ARETHA_SPACE_VARIABLE`), so the rename is one line there plus that
  rebuild. Reason for renaming at all: rule 7, and "windows" beside the Wine demo reads as Microsoft's.
- Kept: the words window, space and manager for the things themselves (`Window`, `tina_window`).

## Open, answered by this task before it closes

- Should the kernel know which modules the page enabled? Today `/dev/win`, `/dev/clip` and
  `/dev/input` exist whatever the page enabled, so `REQUIRES HOST aretha@0` is a statement nothing
  enforces. One word per module in kernel memory, written by the page at boot and at a nena switch,
  would let a file's open answer ENODEV.
- Should a program that uses a module through files alone record it (`dolly.host`), as a client's
  `DOLLY_HOST_REQUIRE` does? Then the loader refuses it where the session lacks the module.
- `host` optional in a manifest, once a second module has no page side.

## Done when

A change to display@0's or aretha@0's header, page side or kernel side rebuilds no toolchain image
(llvm, mojo, python, rust, zig, cmake: `npm run image -- IMAGE --plan`); the tasks above are closed;
`docs/host-modules.md` holds the rules; the three open questions have an answer each.

## Closed (18 December 2026, 18:59)

Done in part: aretha@0 was made by its rules (manifest, header package, the kernel's generic hooks); the rules for a hundred modules stay as written above.

## Decided: dso@0 stays the compiler's (21 December 2026)

dso@0's header and client stay in the seed, with no package: `cc -rdynamic` links its client and
its allocator is in `rdynamic.exports`, so the compiler's driver names it, and rule 6 lists it as a
process contract, an input of every image's build ID. A package would not spare a rebuild (a
contract's change rebuilds every image anyway) and would make every `-rdynamic` link depend on an
installed package. threads@0's client is built by the seed for `cc -pthread` the same way; stack's
is a package (`stack-wrap`). host/README.md says so (its paragraph on what the seed holds).
