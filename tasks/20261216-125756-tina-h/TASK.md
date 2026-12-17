# tina.h: the C side of tina over aretha@0's header, for launcher, bar and whitney.h; Mojo's tina pinned to it

- STATUS: CLOSED
- PRIORITY: 580
- TAGS: tina,aretha,whitney,cher,overnight

## State (17 December 2026, 02:19)

Built on aretha@0's kernel: cher-build (launcher, bar, the managers on tina), mojo-terminal, cher,
cher-phone, terminal (9863ec190). The grep of the Done line finds only the allowed kinds (comments,
session scripts' `export DOLLY_WINDOWS=`, man pages, spaces.c, windows.mojo). Tests in Chrome and
Firefox: cher, workspaces, spaces, nest, phone-shell, surface, whitney c-window, the Mojo terminal
pass, and sdl-cher (SDL and X under wm and phone-shell) and whitney's imgui (02:38); the 10x
series is running. tina.test.mjs is in test:source
(488/488).
In the round (17 December 04:38): round 16's second run needed another full round (the seeds it built were
not yet a fixed point), so feature/aretha-module is merged into round/seed-10 (62e612891) and its
kernel, with the round's umask fix, is the pinned seed kernel (5a9e56fc, 7980383f4); the third run
(work/night-2026-12-09/round16c.log) rebuilds every image with it and runs every suite. Close on its verdict.
Evidence in work/evidence-2026-12-16/aretha (demos.txt, sdl.txt, core.txt, rerun.txt).

## What tina is (the umbrella's Names)

Dolly's library for programs, the one client of Dolly's files and modules, in C (`tina.h`) and Mojo
(`demos/tina/tina/`), mirrors of each other. After this task nothing but tina opens a path of
aretha@0's or defines its record. `demos/tina/README.md` says today "C programs use libc directly, so
the bindings have no C ABI": that sentence goes.

## Steps

1. New `demos/tina/tina.h`: header only (`static inline`), C and C++, over libc and
   `<dolly/aretha.h>`. The mirror of `demos/tina/tina/windows.mojo`'s `space`, `Window` and
   `read_records`, and of `clip.mojo`; no manager's side until a C manager exists. Names:
   ```c
   typedef struct { int ctl, frame, events; uint64_t id; uint32_t width, height; } tina_window;
   const char *tina_space(void);              /* getenv(DOLLY_ARETHA_SPACE_VARIABLE), else DOLLY_ARETHA_ROOT */
   int tina_window_open(tina_window *window, const char *title, uint32_t width, uint32_t height);
   int tina_window_command(tina_window *window, const char *line);   /* a ctl line without its newline */
   int tina_window_resize(tina_window *window, uint32_t width, uint32_t height);
   int tina_window_rows(tina_window *window, uint32_t top, uint32_t rows, const uint32_t *pixels);
   int tina_window_damage(tina_window *window, uint32_t x, uint32_t y, uint32_t width, uint32_t height);
   int tina_window_read(tina_window *window, dolly_aretha_record *records, int capacity);
   void tina_window_close(tina_window *window);
   long tina_clip_read(char *text, size_t capacity);
   int tina_clip_write(const char *text, size_t length);
   ```
   Each returns 0 (or a count) or -1 with `errno`, as libc does. As the Mojo side: the files opened
   with `O_CLOEXEC`; `events` nonblocking, so `tina_window_read` returns 0 where none came and a
   program waits with `poll` on `window->events`; `open` writes `title` and `size` and reads the ID
   from the state line; all paths from `tina_space()`.
2. `demos/cher/launcher.c` and `bar.c` on it: their open sequence (launcher.c:83-98, bar.c:55-70),
   `resize`, the frame's `pwrite` and the `damage` line become tina's calls; their loops read
   `dolly_aretha_record` and name `DOLLY_ARETHA_CLOSE`, `_RESIZE`, `_POINTER`, `_PRESS`, `_RELEASE`
   (launcher's blocking read becomes a `poll`). They no longer include `<dolly/input.h>` or `win.h`.
3. `demos/cher/test/window.c` on tina.h the same way (`spaces.c` stays on the raw files: it tests
   the kernel's). Delete `demos/cher/win.h`.
4. `demos/whitney/whitney.h`: `#include <dolly/aretha.h>` and
   `typedef dolly_aretha_record whitney_record;` in place of its own struct and of the numbers in its
   comment. `abi.mojo` is unchanged (it writes tina's `Record`, the same bytes).
5. Mojo's tina: `desk.mojo` and `shell.mojo` take their default space from `tina.space()` instead of
   the literal `/dev/win`. `windows.mojo` keeps its name and constants tonight (the file is renamed
   with the paths, `tasks/20261216-125756-aretha-names-sdl`).
6. The pin, `demos/tina/tina.test.mjs` (run by `npm run test:source`): it reads the enumerators and
   the record's members from `host/aretha/aretha.h` and the `comptime` constants and `Record`'s
   fields from `demos/tina/tina/windows.mojo`, and asserts the same numbers for every type and
   action tina names and the same fields in the same order with the same widths. An ABI check
   between two languages, not a test of spelling. `demos/tina/test/bindings.mojo` already asserts
   128 bytes.
7. Recipes and sources:
   - `demos/cher/prepare-sources.sh`: drop `win.h`, add `demos/tina/tina.h` as `/tmp/cher/tina/tina.h`.
   - `demos/cher/Dollyfile-cher-build`: `USE /Dollyfile-libdolly-aretha SHA`; `cc -I tina` on the
     launcher and bar lines; its comment names aretha@0 (`host/aretha`), not `kernel/windows.c`.
   - `REQUIRES HOST aretha@0` on the recipes whose programs open windows, and on the images that
     install them (a package's requirement must be declared by its installer,
     `test/host-modules.test.mjs`): `Dollyfile-cher-build`, `Dollyfile-cher`, `Dollyfile-cher-phone`,
     `demos/mojo-terminal/Dollyfile-mojo-terminal`, `Dollyfile-terminal`. Nothing enforces it yet
     (the umbrella's open questions); it is what the image says it uses.
   - Comments that name `kernel/windows.c`: `demos/cher/README.md`, `demos/cher/test/*.mjs`,
     `spaces.c`, `demos/tina/README.md`, `demos/whitney/README.md`. Not `demos/sdl2/` (its rebuild is
     another task).
8. Build: `DOLLY_BUILD_IMAGES=cher,cher-phone,terminal npm run image` (their closure: cher-build,
   mojo-terminal, libdolly-aretha). `npm run image -- cher --plan` first: it must list those and no
   sdl2, x11, mojo compiler or base image. Commit the pins.

## Verify

- `npm run test:source` (the pin; the host-set test).
- `npm run test:demos -- cher whitney mojo-terminal`, each test that this task changed or whose
  program it changed 10 times alone in each browser first (memory: a round confirms, it does not
  search): `phone-shell-browser` (launcher: a tap starts a tile's command), `workspaces-browser`
  (bar), `cher-browser` and `spaces-browser` (window.c), `nest-browser` (a space of its own:
  launcher or `window` inside `nest` opens in the nested space), `whitney/test/c-window-browser`
  and `imgui-browser` (whitney.h; their session needs `libdolly-aretha` installed before `cc`).
- `demos/cher/test/sdl-cher-browser`: SDL windows still open (their driver is untouched).

## Done when

- `grep -rn 'dev/win\|DOLLY_WINDOWS\|WIN_EVENT\|dolly_input_event' demos/cher demos/whitney demos/tina`
  finds only `demos/tina/tina/windows.mojo`, the session scripts' `export DOLLY_WINDOWS=`, the
  managers' man pages, comments, and `test/spaces.c` (the raw files, on purpose). `tina.h` takes
  both spellings from the header.
- launcher and bar hold no open sequence of their own; `demos/cher/win.h` is gone.
- The pin test fails when a number or a field is changed on one side.
- The tests above pass in both browsers; the kernel pin and the image inputs are the header task's.

## Closed (18 December 2026, 06:28)

The core round's verdict passed on 8167f3756 (04:59), every image rebuilt with tina.h and aretha@0's
kernel; merged into main --no-ff (ede63fca2), cher's branch onto it (33199c69f). On main: the Done
line's grep finds only the allowed kinds (comments, session exports, man pages, tests' session
commands, spaces.c, windows.mojo); demos/cher/win.h is gone. tina.test.mjs, cher, workspaces,
spaces, nest, phone-shell, surface, sdl-cher, whitney's c-window and imgui passed in both browsers on
the merge's images (work/night-2026-12-09/cher-tests.log).
