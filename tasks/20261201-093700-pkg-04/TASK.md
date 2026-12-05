# Autoconf's configure never runs under Slop inside Dolly: seven builds are configured on the host in Podman

- STATUS: CLOSED
- PRIORITY: 230
- TAGS: audit,slop,bootstrap

## Closed, 5 December 2026

Measured (2 December), decided by the owner (`umask` and `chmod` that store nothing) and done:
the seven builds configure inside Dolly. `feature/configure-inside` is in main: zsh, libffi,
OCaml, Emacs, Emacs with GTK and CPython run their own `configure` over `gnu-config` (their
host prepare scripts are gone), and GNU Make is configured inside by `system-build` (`f5758b9fe`,
option a; `scripts/prepare-make.sh` only fetches and patches). `docs/sources.md` names the one
host configure left, OpenSSL's Perl `Configure` for Ladybird. Round 5 built every image on it and
passed zsh, python, python-data, ocaml, ocaml's fixpoint and emacs in Chromium and Firefox, and
opened `emacs-gtk` in a window and fullscreen from its desktop tile
(`work/night-1201/build/round-seed5-demos.log`). Of the core findings, `cc -S`,
`-print-search-dirs` and `-s` after cast emulation (`4ae1d38eb`), `prctl` and `getauxval` left out
(`04da13df4`), `futimens(AT_FDCWD)` and an interrupted `nanosleep` (`60f1089a6`) are fixed. Not
carried: sbase `grep` stops a line at a NUL (upstream's behaviour; CPython's `config.site-dolly`
answers the check it breaks).

From the audit of 2026-12-01 (`work/audit-1201/REPORT.md`, Unix philosophy and on track).

## What it is

AGENTS.md's Goal: programs "built from their upstream sources inside the sandbox itself".
`docs/sources.md:35-36` allows an exception: "Host preparation may configure and patch pinned
trees deterministically and reviewably, but must not compile the programs an image claims to
build."

Under that exception the most common upstream build script, an Autoconf `configure`, is run on
the host for every program that has one and is not CMake or Meson: `scripts/prepare-make.sh`,
`demos/python/prepare-cpython.sh` (`emconfigure ./configure` in the Emscripten container, line
82; "podman or docker is required to configure CPython", line 75), `prepare-libffi.sh`,
`demos/zsh/prepare-zsh.sh`, `demos/ocaml/prepare-ocaml.sh`, `demos/emacs/prepare-emacs.sh`,
`demos/gtk-apps/prepare-emacs-gtk.sh`; Ladybird's OpenSSL `Configure` also runs at staging
(`demos/ladybird/Dollyfile-ladybird-deps:14`). The image then compiles the configured tree.

Inside Dolly, Slop does run large scripts: FFmpeg's configure (not Autoconf), CMake's bootstrap,
Make recipes, 1,797 `SLOP` rows of the catalog; natively it is tested on 209 cases against Bash
under ASan and UBSan. An Autoconf configure stops at `config.status`, which calls `umask`; Slop
refuses it by name (`programs/slop.c:3481`: "Dolly has no permission bits"), following the
owner's ruling of 2026-10-14 against stored modes, umask and chmod.

## What it costs

- A fresh checkout needs Podman or Docker and the Emscripten container to prepare seven builds,
  so "from a compiler seed, Dolly builds the rest" has a host step for each of them.
- CPython is configured by `emconfigure`, that is, as an Emscripten target, on the host: the
  detection AGENTS.md's Porting rules care about ("Do not claim Linux or AMD64 to pass
  detection") happens outside the sandbox where Dolly's own answers are not the ones tested.
- Slop's corpus lacks the script a Dolly user is most likely to run on an upstream tarball:
  `./configure && make` does not work in a session.

## The question

This is not a proposal to add permission bits; that is decided. It is whether `umask` is the only
thing between Slop and Autoconf (then: a `umask` that accepts and ignores, or reports 022, is a
shell builtin and stores nothing), or the first of several. And whether configuring inside is a
goal at all, or the host step stays as `docs/sources.md` words it.

## What would settle it

Measure: run one of the seven configures (zsh's is the smallest) under Slop inside `cc` with a
`umask` that prints 022 and stores nothing, in a scratch build, and list what stops it next and
how long it takes (FFmpeg's went from 331 s to 19 s once utilities ran in the shell). The audit
did not run it.

## State, 1 December 2026

The integrator's to do: in a scratch build, find whether `umask` is the only thing stopping an Autoconf configure under Slop, and bring the result to the owner (his 2026-10-14 ruling on permission bits stands until then). Not started.

## State, 2 December 2026: measured; three things stop it, none stores a mode

zsh 5.9.2's configure (Dolly's patch applied, the host's cache answers for the terminal library),
under Slop in a session of `system` (`work/evidence-2026-12-02/pkg04/`: the probe, each run's
output and `config.log`):
1. Unchanged: stops at once. `config.guess` calls `umask 077` to make its temporary directory, and
   Slop refuses `umask` ("Dolly has no permission bits"); `config.status` does the same later.
2. With those `umask` calls made no-ops: `config.guess` cannot name the build system
   (`uname -s` says Dolly, which it does not know), and `config.sub` refuses
   `wasm64-unknown-dolly` ("OS 'dolly' not recognized"). With `--build=wasm64-unknown-none`
   (which claims neither Linux nor Emscripten) every check runs, about 400 of them.
3. Then `chmod +x config.status` fails: Dolly has no `chmod`.
4. With `chmod +x` a no-op too, configure completes and writes its summary: 24 s in Chromium,
   32 s in Firefox.

So `umask` is not the only thing; the three are `umask` and `chmod` (each could be a builtin that
accepts and stores nothing) and the build triplet (a `--build` the recipe gives, or Dolly in the
`config.guess` and `config.sub` copies each tarball carries). Not compared yet: the configured
tree against the host's (`prepare-zsh.sh` configures for Emscripten in the container).
For the owner: whether Slop's `umask` and `chmod` may accept and store nothing, so that
`./configure` runs inside Dolly (the ruling of 2026-10-14 stands until then).

## State, 2 December 2026: the owner's answer, done

The owner (2 December): "sure add umask and chmod as noops". Slop's `umask` is a builtin that
accepts a mask (octal or symbolic), keeps none and reads `0022` (`-S`: `u=rwx,g=rx,o=rx`); a mask
of another form fails. `chmod` is a command of the core (`programs/commands/chmod.c`, in
`system-tools` and `posix`): each FILE must exist and MODE must have a mode's form; it changes
nothing. `help`, `docs/slop.md` say so; Slop's suite has the case against Bash, `default`'s cases
a step. Left for configuring inside Dolly: the build triplet (`--build=wasm64-unknown-none`, or
Dolly in `config.guess` and `config.sub`) per recipe, and comparing a tree configured inside
with the host's.

## State, 3 December 2026, 18:30 JST: six of the seven configure inside Dolly; make waits on the bootstrap order

The plan of 2 December, 22:40 JST (round 1 had shown what the Emscripten container's answers
cost on Dolly's own libc; the owner: improve every recipe the new libc benefits): the triplet
once in the core, then each recipe configuring inside with only the answers that state policy.
Branch `feature/configure-inside` (`work/pkg04`, from main `c4217000b`), for round 2.

**The triplet** (`d6bbb0699`): GNU config at `428664896cf9` (`config/source-pins.sh`,
`config/upstreams.json`) with `config/gnu-config-dolly.patch`, two hunks: `config.guess` maps
`uname -s` Dolly to `MACHINE-unknown-dolly`, `config.sub` accepts `dolly`. They are a package of
the core, `gnu-config` (`Dollyfile-gnu-config`, `/usr/share/misc/config.{guess,sub}`), whose rows
check `config.guess` and `config.sub` against `cc -dumpmachine`; a recipe takes it with `USE`
(for its build alone) and copies the two over its tarball's. Not in `system`: most images never
read them, and adding it there repins every image built `FROM` it; a session gets them with
`amy install gnu-config`.

**How it was checked.** No image was built: the round builds them. Each recipe's new rows ran
by hand (its `SOURCE` and `SLOP` rows turned into one script) in a Donna session (round 1's
`donna`) of round 1's `default` with the packages the recipe has (`amy install cc gzip git tar
curl`, and libterminfo and binaryen for zsh; sqlite, bzip2, xz, zlib and libffi for CPython)
and gnu-config's files in `/usr/share/misc`; Emacs with GTK in a session of `gtk-build`, with the
files of round 1's gtk3, libxml2, librsvg2.40 and emacs packages, then of the emacs package
these rows built. The engine's environment was matched where a check reads it (`EXPORTS ENV`,
stdin not a terminal). Each configured tree was compared with round 1's outside one
(`work/night-1201/dist/static`). Times are Donna's, native, not a browser's, on a machine other
work loaded. Logs and the downloaded trees: `work/pkg04-scratch/`.

| Recipe | configure | the recipe's build | its checks | stated answers |
| --- | --- | --- | --- | --- |
| zsh (`4d7b1a826`) | 11 s, 16 s | upstream's `make -C Src -j4`, 19 s, 35 s | pass | `wait3`, `prctl`, `setupterm` |
| libffi (`3f24d4ee9`) | 2 s | its six sources | pass | none |
| OCaml (`de0312534`) | 7 s | world 67 s, bootstrap 126 s (fixpoint) | pass | `getauxval`, `prctl` |
| Emacs (`09782ea4b`) | 18 s | 2511 s, of which the Lisp 2198 s (the machine was loaded) | pass, `31.1 dolly` | threads, `FIONREAD`, `tputs`, `fchmodat` |
| Emacs with GTK (`09782ea4b`) | 29 s, 22 s | C and dump, 32 s, 27 s | `(31.1 t t t)`, over round 1's emacs package and over the one this branch built | Emacs's four |
| CPython (`d21df0c16`) | 24 s | 128 s | all, pip too | `config.site-dolly` (below) |

What each host step keeps is what `docs/sources.md` now says the host does: fetch, verify,
patch (the prepare scripts of the six are gone; libffi's source is upstream's tarball as it is,
and Emacs with GTK reads the emacs package's).

**What the trees differ in**, inside against outside, and why:
- zsh's `config.h`, 26 lines. Run tests that a cross build guesses: `GETCWD_CALLS_MALLOC`,
  `PRINTF_HAS_LLD`, `REALPATH_ACCEPTS_NULL`, `TGETENT_ACCEPTS_NULL`, `HAVE_STRCOLL`,
  `LONG_IS_64_BIT`, `RLIM_T_IS_UNSIGNED` (not long long). Fixed for Dolly: `HAVE_LINK` and
  `HAVE_FIFOS` off (Dolly has neither; outside both were on, so history locking used `link`),
  `PATH_DEV_FD` (`/proc/self/fd` outside) and `PATH_WTMP_FILE` gone, `OSTYPE` `dolly`. Found in
  libc or libterminfo: the utmpx calls, `getxattr`, `initgroups`, `ospeed`, `sighold`,
  `sigrelse`, `sigqueue`, `tiget*`. Upstream's `--with-term-lib=terminfo` replaces seven cache
  answers, and zsh's own Makefiles build the 13 modules the recipe's makefile listed.
- libffi's `fficonfig.h`, one line: `HAVE_HIDDEN_VISIBILITY_ATTRIBUTE` is off, its check runs
  `cc -S`, which Dolly's `cc` refuses. `ffi.h` and `ffitarget.h` are the same bytes.
- OCaml: `m.h` the same; `s.h` gains `pthread_setname_np`, `initgroups`, `shmat` and
  `pthread_getaffinity_np` (libc's); `SHELL` is `/bin/slop` (the container's `/bin/bash` before).
  Of the four outside answers none is needed: `posix_spawnp` and the missing `<xlocale.h>` are
  found, strip is missing here too, libtool measures 262144 bytes of command line.
- Emacs's `config.h`, 36 lines, and gnulib: outside, 20 gnulib replacements (`faccessat`,
  `fcntl`, `fdopendir`, `fstatat`, `getdelim`, `getline`, `lstat`, `malloc`, `mktime`,
  `pselect`, `readlink`, `readlinkat`, `realloc`, `realpath`, `timegm` ... the cross build's
  pessimism); inside 6 (`free`, `futimens`, `nanosleep`, `pipe2`, `symlink`, `utimensat`), each a
  run test that failed on Dolly. Found: `sysinfo` (so `memory-info`), `copy_file_range`,
  `renameat2`, `sched_getaffinity`, `futimes`, `lutimes`, `malloc(0)` non-null; `find -delete`
  is `-exec rm -f {} +`, as Dolly's `find` has no `-delete`; the configuration name is
  `wasm64-unknown-dolly` (`emacs-dolly.patch` matches it), so `/usr/libexec/emacs/31.1/`'s
  directory is renamed. Outside answers gone: `getrandom`, `malloc_trim`, `sysinfo`, the tools.
- Emacs with GTK: the same, and the X checks run on gtk-build's libraries instead of
  `emacs-gtk-pkg-config` and empty archives: XRender, XRandR, Xinerama, Xfixes, Xcomposite,
  XShape, XSync, XCB, session management and XIM's functions are found (outside, none);
  `PKG_CONFIG='pkg-config --static'` gives the link the static libraries' own.
- CPython's `pyconfig.h`, 33 lines: libc's `getrandom`, POSIX semaphores (`sem_timedwait`),
  `copy_file_range`, `futimes`, `lutimes`, `sched_*`, `getgrouplist`, `initgroups`,
  `getspent`, `pthread_[gs]etname_np`, `sigrelse`, a working `tzset`, computed gotos;
  `max_align_t`'s alignment 16, Dolly's; no `uuid/uuid.h` (Emscripten's sysroot had it). The
  Makefile builds grp, pwd, syslog, resource and `_hmac` too; `host_prefix` is `/usr`. Platform
  names come from upstream's inputs instead of seds: `MACHDEP=dolly` preset (uname gives
  `dolly0`), `dolly_0_wasm64` in `Misc/platform_triplet.c` (a patch hunk), `LDSHARED`,
  `LDCXXSHARED`, `LINKFORSHARED` preset. `config.site-dolly` keeps its policy answers, drops what
  a cross build could not run, and adds the float word order (configure greps the program for a
  double's bytes; sbase `grep` matches nothing past a NUL), libutil's `openpty`/`forkpty` (musl's
  empty libutil made the `-lutil` check find libc's) and `n/a` for `_posixsubprocess`,
  `_posixshmem`, `_multiprocessing` and the three `_interp*` modules.

**Make, stopped.** Its configure runs inside (7 s; upstream's `make` builds it in 6 s) and
`lib/*.h` are the same bytes; `config.h` differs in 10 lines: `getrlimit`, `setrlimit`,
`eaccess`, `gettimeofday`, `strcoll` found; `HAVE_WORKING_FORK` off; `MAKE_HOST`
`wasm64-unknown-dolly`; `MAKE_CXX` `c++`, where round 1's make has `CXX =
/emsdk/upstream/emscripten/em++` built in (`make -p`: a default C++ rule runs a program Dolly
has not); `mkfifo` (ENOSYS) and `ttyname` (always ENOENT) stay stated. What stops it is not
Dolly: system-build compiles make before any tool a configure runs (`sed`, `grep`, `awk`,
`expr`, `tr`), which system-tools builds with make (sbase's Makefile, awk's). Measured: with a
`PATH` of core's commands, sbase's `TOOLS` of `Dollyfile-system-tools`, awk, `chmod` and the
compiler alone, and `GREP`, `EGREP`, `FGREP` and `SED` named (else Autoconf's check of them runs
`diff`, which is git's), configure completes and writes the same `config.h`. So the integrator
decides between (a) system-build compiling sbase's tools, awk and `chmod` with `cc` rows before
make, then configuring make inside (with `config.guess` and `config.sub` its own `SOURCE` rows:
gnu-config is built `FROM` system-tools, whose `sed` and `uname` its checks run), and (b)
system-tools rebuilding make, configured inside, over the bootstrap one, which stays
configured outside. Until then `prepare-make.sh` stays, and `docs/sources.md` names it (and
OpenSSL's Perl `Configure` for Ladybird).

**Left, and not confirmed:**
- The recipes as the engine runs them: round 2 builds them (`USE gnu-config` included).
- Emacs with GTK in a window: only `--batch` ran; the X extensions it now finds are not tried.
- For the core (none blocks a recipe): libc keeps `prctl` and `getauxval` public without
  `<sys/prctl.h>` and `<sys/auxv.h>`, so every configure finds them and the compile fails
  (zsh, OCaml state them); `cc` refuses `-S` and `-print-search-dirs`; sbase `grep` stops a
  line at NUL; gnulib finds `futimens(AT_FDCWD, NULL)` not failing with `EBADF` and the ctime
  older than the atime it set, and `nanosleep` "mishandles large arguments";
  `cc -s --dolly-cast-emulation` fails in wasm-opt (zsh's configure adds `-s` unless `LDFLAGS`
  is set).
