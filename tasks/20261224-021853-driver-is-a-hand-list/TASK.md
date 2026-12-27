# The cc driver is a hand-kept list of clang's flags, and each missing one costs two rounds

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: audit,compiler,architecture,toolchain,compatibility,parked

## State
Found by reading `programs/compiler.cpp` whole, 24 December 2026, at main e65e5edec; not run. The round branch does not
touch it. Tasks were searched for "clangDriver", "clang::driver" and "clang's own driver": none holds the question.

## The finding
`parse_driver_options` (lines 350-678) matches each option by hand and ends in "unsupported option". It then builds cc1's
arguments itself, with pieces of clang's logic copied, such as the floating-point flags. LLVM is linked in,
and its library with exactly this job, `clangDriver`, is not used. 20 commits have changed the file since 1 November;
several only taught it an option (`-Xlinker`, `-print-search-dirs`, `-S`, `-static`, `-flto`). A change here is in
the seed, so every image rebuilds, and images hold the new driver a round later.

What differs from clang today, besides the two findings of their own (`-o /dev/null`, `--no-undefined`):
- `cc -c a.c b.c` is refused ("-c requires exactly one source input", `compile_only`). Clang makes both objects. Plain Makefiles
  and agents write it.
- Without `-O` the driver compiles at `-O2` (line 878), clang at `-O0`. It shows in debugging, in `-Wmaybe...`
  style warnings and in undefined behaviour that a plain `cc x.c` elsewhere hides. No document or help text says so.
- Linking objects made with `-g` without `-g` on the link line strips their debug information (lines 2030-2041: strip when
  `debug_info` is None). Clang keeps it. `cc -g -c x.c && cc x.o` gives a program without names or lines, silently.
- `-E -MD` prints the source and writes no dependency file, silently. `-x LANG` counts for every input, not those after it.
- Refused by name: `-O`, `-Og`, `-Ofast`, `-M`, `-MM`, `-ggdb`, `-gdwarf-N`, `-r`, `-nostdlib`, `-pie`/`-no-pie`, `-static-libgcc`,
  `-frtti`, `-dumpversion`, `-print-file-name=`, `-x assembler-with-cpp`. Clang takes all of them.
- `ar` takes `r`, `q`, `s`, `c` and `D` only: `ar t`, `ar x`, `ar d` and the letters `u` and `v` are refused. Automake's
  default `ARFLAGS` is `cr` or `cru`.
- `cc --version`, `ld --version` and the toolchain line give three different version texts, with 24 written in each by hand
  and in every path to `/usr/lib/clang/24`.

What it costs the ports: `demos/rust/rust-linker.c` is a program that filters a linker line for this driver;
`demos/gtk-apps/Dollyfile-evince:20`, `demos/libc-test/Dollyfile-libc-test:12`, `demos/qt/Dollyfile-qtbase:47` and
`demos/zero-ad/Dollyfile-spidermonkey:47` each say in a comment what "Dolly's cc does not have", and work round it.

## Ways to reconcile
Recommended: a trial, outside the round, of clang's own driver with a small `ToolChain` for Dolly's triple. It would supply cc1's
arguments and the link line; the wrapper keeps what is Dolly's: staging, the profiles, validation and stamping. LLVM is patched for
Dolly's OS already. To measure first: the size it adds to the compiler (about 100 MB now, read by every start), and that it runs
its jobs in one process (`-fintegrated-cc1`, as Dolly has no fork). If it holds, some 400 lines leave and the list ends.

Other, cheaper: mend the silent ones above in the next batch (several inputs, the kept debug information, `-E -MD`, `-O`), and
say `-O2` in `cc --help`. This is worth doing even if the trial starts.

## Done when
Either the trial's figures are written down with a decision, or the silent differences are gone and
`cc -c a.c b.c`, `cc -g -c x.c && cc x.o` and `ar t` behave as clang's and LLVM's.

## Also from 20261224-094518-cc-refuses-what-clang-takes, closed into this one

That task has the table of options that stopped a build, and two demos that need LLVM's text (`cc -S -emit-llvm -fno-discard-value-names`, refused 14 times
of 14). A way between the two above: an option `cc` does not know by name goes through Clang's own option table (`getDriverOptTable`), what cc1 knows is
passed on, the rest is refused by name as today. Done also when tmux builds with `-iquote`, Poppler with `-fno-check-new`, and `cc -fno-such-thing` still fails.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
