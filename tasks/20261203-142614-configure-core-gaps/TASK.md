# What configuring inside Dolly found in the core: six gaps, none blocking a recipe

- STATUS: CLOSED
- PRIORITY: 140
- TAGS: libc,toolchain,commands,arch-06

Closed 4 December 2026: five fixed, one Dolly's answer (3), each held by a case that passed in
round 4 on Dolly's libc, whose merge is on main (cd0c9a278) with all six commits below:
`test/core-browser.mjs` (the toolchain cases, `gnulib-checks.c` among them) in the browser suite,
all passed (`work/night-1201/build/round-seed4-browser.log`); `test/cpp-browser.mjs` (`cpp.json`)
there too; `demos/tools/test/cast-emulation-browser.mjs` in the demo suite, Chromium and Firefox
(`round-seed4-demos.log`).

Found by `pkg-04` (3 December 2026), running Autoconf and gnulib checks of zsh, libffi, OCaml,
Emacs and CPython inside Dolly on round 1's images (details and logs: that task's 13:40 section,
`work/pkg04-scratch/`). Each recipe works around its case today.

1. The libc exports `prctl` and `getauxval` but installs neither `<sys/prctl.h>` nor
   `<sys/auxv.h>`: a configure's link test finds them, the compile then fails (zsh and OCaml
   state them unavailable). Either the headers with the functions' Dolly behaviour, or neither.
2. `cc` refuses `-S` (assembly output) and `-print-search-dirs`; libffi's build asks for the first.
3. sbase `grep` ends a line at a NUL byte, so a match after one is missed.
4. `futimens(AT_FDCWD, NULL)` does not fail with `EBADF`, and the change time it leaves is older
   than the access time it set (gnulib's `futimens` test).
5. `nanosleep` mishandles large arguments (gnulib's test; which values, not yet read).
6. `cc -s` with `--dolly-cast-emulation` fails in wasm-opt; zsh's configure adds `-s` unless
   `LDFLAGS` is set.

Done when each is fixed or recorded as Dolly's answer, with a case that holds it.

## State, 3 December 2026, 18:25 JST: five fixed for round 3, one Dolly's answer, one kernel half open

On `fix/round3-a`, each checked before its commit (the commits say how):
1. `prctl` and `getauxval` left the public interface with their headers (`14c7a4640`); the
   thread-name functions answer ENOSYS without `prctl`; zsh's and OCaml's answers went.
2. `cc -S` writes assembly text (libffi's `.hidden` check), `-print-search-dirs` is accepted
   (`4ae1d38eb`; cases in `test/cases/cpp.json`).
3. sbase `grep` stays a text tool, as POSIX has it: it matches `strstr`/`regexec` on a line,
   musl's `regexec` has no `REG_STARTEND`, and the one configure check that greps a binary
   (CPython's float word order) keeps its answer in `config.site-dolly`, which is so
   (WebAssembly is little-endian). Dolly's answer; nothing changes.
4. `futimens(AT_FDCWD, NULL)` fails with EBADF (`60f1089a6`, case `gnulib-checks.c`). The
   change time: the kernel's WasmFS sets the access and modification times and leaves the change
   time (`__syscall_utimensat`), where Linux sets it to now. The kernel's two times operations
   now mark the file changed unless both times are omitted (`d94dfc726`, a kernel change, no
   round needed). `gnulib-checks.c` checks futimens, utimensat and both omitted: on round 3's
   pre-flight images in `capture` it exited 8 (the futimens change time) on the old kernel and
   passes on the new one, in Chromium; Linux passes the same checks.
5. `nanosleep`: an interrupted sleep near `time_t`'s maximum left 18446744050 s (its deadline
   cut at 2^64 ns); it now leaves the request less the time slept (`60f1089a6`; gnulib's check
   passes in Chromium).
6. `cc -s` with `--dolly-cast-emulation`: `--strip-all` dropped `target_features`, so
   `wasm-opt` rejected the program's atomics, memory64 and bulk memory; under cast emulation
   `wasm-opt` strips after its pass (`4ae1d38eb`; `cast-emulation-browser.mjs` runs a stripped
   host); zsh's `LDFLAGS=` workaround went.
