# What an autoconf configure needs from Slop and Dolly: measured with four real ones

- STATUS: CLOSED
- PRIORITY: 230
- TAGS: slop,compatibility,corpus

The Pi skill says "upstream ./configure scripts usually need more shell than
Slop has". Measured 2026-10-06 on `core/concurrent-pipelines`: the native Slop
(`src/slop.c` with `test/fixtures/native-spawn.c`, host tools) ran four
upstream `configure` scripts, each also under Bash 5 in a second build
directory, and the output and every generated file were compared.

| Package | `configure` | Checks printed | Result under Slop |
| --- | --- | --- | --- |
| GNU Make 4.4.1 (autoconf 2.71, automake) | 16,987 lines | 211 | same output, same files |
| libffi 3.5.2 (autoconf 2.72, libtool) | 24,407 lines | 144 | same output, same files (`--build` given) |
| CPython `823f0323` (plus `Modules/makesetup`) | 975 KB | 798 | same output, same `Makefile`, `pyconfig.h`, `Modules/config.c` |
| GNU bison 3.8.2 (gnulib) | 1.48 MB | 545 | same output, all 329 generated files equal |

"Same" is after replacing the build directory and the shell's path, and with
`CONFIG_SHELL` set to Slop and `_as_can_reexec=no` so that `config.status`,
`config.sub` and `libtool` run under Slop too. It needs the seven fixes below
and `umask`, which is not committed (see 8).

## What they needed, in the order they failed

1. `"$as_dir$ac_word${1+' '}$@"`: a quoted `$@` inside a word was refused
   when the script was read, so no `configure` parsed at all. Fixed
   (`2de376bd`): one field per parameter, joined by a space where fields do
   not split.
2. `${1+"$@"}`, the pre-POSIX spelling of `"$@"`, in every M4sh preamble.
   Fixed in the same commit, as that exact word. Any other `"$@"` nested in a
   `${...}` word still joins and resplits (not POSIX); no script here has one.
3. `$LINENO`. Without it autoconf looks for a better shell and `exec`s it, or
   rewrites itself with `sed` and `chmod +x`. Fixed (`8ba77e3a`).
4. `trap ... 1 2 13 15`: `PIPE` could not be trapped. Fixed (`ffef482a`).
5. `( sleep 1 ) & am_sleep_pid=$!` (automake). Fixed in the same commit: a
   subshell of one simple command is that program; other compound commands
   after `&` stay refused.
6. `cat >"$tmp/defines.awk" <<\_ACAWK ||` with the failure branch after the
   here-document's body (every `config.status`): the newline was a separator,
   so the failure branch always ran. Fixed (`83d1ac2b`).
7. `for i in ${*-Setup}` (CPython's `makesetup`). Fixed (`84e48173`).
8. `umask`: `(umask 077 && mktemp -d "./confXXXXXX")`, then
   `(umask 077 && mkdir "$tmp")`, in every `config.status` and `config.guess`;
   both fail and the script stops. OPEN: `20261006-120641-umask` (file modes).
   The runs above used an uncommitted Slop that accepts `umask`.

## Not shell syntax, and still in the way inside Dolly

- `chmod`: `test $as_write_fail = 0 && chmod +x $CONFIG_STATUS || ac_write_fail=1`
  ends every `configure` with "write failure creating config.status" where
  there is no `chmod` command (5 to 20 uses per script). Same task as 8.
- `test -x`: `as_fn_executable_p` is `test -f "$1" && test -x "$1"`, called
  224 times by Make's `configure` to find `cc`, `grep`, `install` and the
  rest on `PATH`. Whatever file modes become, every program in an image must
  answer it.
- Identity: `config.guess` cannot name Dolly (`uname` is `Dolly wasm64`) and
  `config.sub` rejects an operating system it does not know, so a package
  with `AC_CANONICAL_HOST` (libffi, bison, CPython) stops at "cannot guess
  build type" or at `--build=wasm64-unknown-dolly`. `AGENTS.md` forbids
  claiming Linux. This is the first failure that is not Slop's or the
  kernel's, and no shell work removes it.
- `exec`: with `CONFIG_SHELL` set, or when a shell that passes more of
  autoconf's tests is found, `configure` runs `exec $CONFIG_SHELL "$0" "$@"`,
  which Slop refuses by decision (`docs/slop.md`). Inside Dolly no other shell
  exists, so the search finds none and the script continues in Slop; the
  refusal was hit natively only because `/bin/bash` exists here.
- libtool's shell test runs `PATH=/empty; test "X\`printf %s $ECHO\`" = "X$ECHO"`
  and so only passes where `test` and `printf` are builtins. It is in the
  "suggested" set: failing it only starts the search for another shell.
- Cost: Make's `configure` runs 14,932 traced commands, of which `test` 1,898
  and `printf` 1,561 are programs in Dolly and builtins in every other shell;
  with `rm` 415, `cat` 348, `grep` 188, `mv` 142 and `sed` 124 that is about
  4,700 Workers before the compiler runs once. Measured natively
  (`slop -x`); the time inside Dolly is not measured. Builtin `test`, `[`,
  `printf` and `echo` would remove about three quarters of them.

## POSIX probes (60 one-liners in dash, Bash and Slop; 2026-10-06 night)

Slop differed from both shells in twelve. Fixed, each with cases against Bash:

- `$'...'` with its C escapes (POSIX.1-2024) (`2807b144`).
- `$((x=7))`, `$((x+=2))` and the other assignments, and `?:` (`3902de9e`).
- Field splitting: literal text was split (`IFS=:; set -- a:b$x` gave two
  words) and `a::b` lost its empty field (`1e1af65c`).
- A tilde after each colon of an assignment: `PATH=$PATH:~/bin` (`464cc3a7`).
- `f() ( ... )` and any other compound command as a function body (`71d0d6b7`).
- `${x:+"$x"}`: the quoted part split and globbed (`bef602ba`).
- `${x%"$suffix"}` and `${x%\*}`: what a pattern quotes was still a
  pattern (libtool's `func_stripname`).

Open, found by the probes:

- `readonly`, `hash` and `times` are not builtins ("command not found").
  None of the scripts measured here uses them (0 uses in four `configure`
  scripts, `ltmain.sh`, `config.guess`, `install-sh` and CMake's `bootstrap`),
  so by `docs/slop.md` they wait for a need.
- `exec PROGRAM`: refused, and stays refused until the process contract has
  an exec (`tasks/20261006-214244-process-exec`); see the list below. libtool's
  wrappers are blocked on that task.
- The same scripts call `printf` 9,963 times and `eval` 1,165 times.

## `exec PROGRAM`: the uses seen, for `20261006-214244-process-exec`

Slop refuses it ("replacing the shell with a command is unsupported", status
2). Every use below relies on the arguments, the exported environment, the
inherited descriptors 0 to 2 and the program's exit status reaching the
caller; the last column is what it relies on beyond that. Counted in the four
`configure` scripts, libffi's libtool and automake helpers and Git's scripts;
no further research.

| Where | Use | Beyond status, environment and stdio |
| --- | --- | --- |
| every `configure`, twice | `exec $CONFIG_SHELL $as_opts "$as_myself" ${1+"$@"}` to restart under a better shell | `_as_can_reexec=no` exported first; not reached inside Dolly, where no other shell exists |
| every `config.status` | `exec "$@"` for `--recheck` (reruns `configure`) | descriptors 5 and 6 opened earlier by `exec 6>&1` stay open; Make checks the status |
| libtool's wrapper of an uninstalled program (`ltmain.sh:5737,5747`) | `exec "$progdir/$program" ${1+"$@"}` after exporting the library path | the pid: a test harness signals or waits for the wrapper's pid and means the program; pipes on 0 and 1 |
| `libtool --mode=execute` and `--mode=install` (`ltmain.sh:11487`) | `eval exec "$exec_cmd"` (a debugger or test, or libtool itself with `--finish`) | the terminal and Ctrl+C for a debugger: one process, not two |
| automake `compile` (2) and `depcomp` (1) | `exec "$@"`: run the compiler unchanged | Make signals the wrapper's pid on interrupt |
| `install-sh:353` | `(umask $mkdir_umask && ... && exec $mkdirprog -p -- "$tmpdir/a/b") >/dev/null 2>&1` | the mask set in the subshell; the exec must end only the subshell |
| Git: `git-merge-one-file.sh` (6), `git-instaweb.sh`, `git-web--browse.sh` | `exec git update-index ...` | nothing more |

- The catalog's recipes and in-image scripts use it zero times;
  `demos/rust/rustc.sh` runs `rustc-real` as a child where a wrapper would
  write `exec`.
- All but the first two are "run this as my last act". Only the libtool
  wrapper and `compile`/`depcomp` need the pid to stay the same, and only for
  signals from a parent; none reads the pid.
- A subshell is not a process in Slop, so `( ...; exec prog )`, `$(exec prog)`
  and a pipeline stage cannot be replaced by a contract operation: there Slop
  has to run the program and end the subshell with its status, whatever the
  contract gains.
- After a failed `exec` the scripts print a message and exit; POSIX has a
  non-interactive shell exit at once (127 not found, 126 not executable).
- Programs, not scripts, that call `execvp` and have no spawn path, in the
  sbase the catalog builds from: `env`, `nice`, `nohup`, `time`, `xargs`,
  `find`, `flock`, `chroot`, `setsid` (none is in the tool list today; Dolly
  has its own `env`, `time`, `xargs` and `find` over spawn).
- A shell-level stand-in (spawn, pass on HUP and TERM, exit with the status,
  no traps) was written tonight and discarded uncommitted when the owner chose
  the contract operation.

## libtool under Slop (2026-10-06 night, native)

libffi 3.5.2 built with `make -j4` in the two configured directories: the 41
`libtool` compile and link runs under Slop print the same log as under Bash
(sorted, paths normalised) and leave the same files, `libffi.la` and the same
exported symbols in `libffi.a` (59) and `libffi.so` (29).
`make install DESTDIR=...` installs the same 12 files. Not exercised: the
wrapper of an uninstalled program and `--mode=install`'s `--finish`, which
need `exec` (above).

## 1,800 real `/bin/sh` scripts (2026-10-06 night, native, parse only)

Every file under the cached upstream sources of Git, 0 A.D. (with
SpiderMonkey), sbase, CPython, bison, CMake, curl, awk, LLVM's utilities,
Ninja, Make and Neovim whose first line is `#!/bin/sh`: 1,800 files.

- `dash -n` reads 1,768 of them; `slop -n` read 1,767 of those. The one
  failure, a line break before `in` (`case $1` / `in`, libffi's `msvcc.sh`),
  is fixed for `case` and `for` (`7974c5c9`). Parsing proves syntax only:
  Slop decides expansions and builtins when a line runs.
- Parameter expansions: 13,520 `${...}` in those files, 21 shapes. Slop
  refuses 34 of them, none POSIX: Bash arrays (21), `${VAR:0:1}` and
  `${VAR/a/b}` (3), template placeholders and text that is not shell (10).
- Builtins and options counted at command position; what Slop still lacks
  and a script here uses. OPEN, each small and POSIX, none done:
  - `set -f` / `set +f` (24 uses): every `install-sh` splits a path with
    globbing off. Slop answers "only e, u, x" and globs.
  - `cd -P` and `cd -L` ("expected at most one directory"); `pwd -P` is used
    19 times, and Dolly's `pwd` already takes it.
  - `hash NAME` as "is this command there" and `hash -r` (8 uses in 7 files):
    "command not found".
  - `readonly` (5 uses: curl's `wcurl`, CMake's `cmredbg/run.sh`).
  - `set -v` (4, 0 A.D.'s release scripts, as `set -ev`).
- Used and already there: `trap` with 0, 1, 2, 3, 13, 15 and their names,
  `read -r`, `command -v`, `local`, `type`, `umask` (105 uses in 36 files; on
  `core/file-modes`).
- Used and outside the target: `function` (45 uses in 18 files), `local -a`,
  `printf %q`, `test ==`, `shopt`, `let`, `set -m`.
- Lists and scripts: `build/pipelines-evidence/shcorpus/` (not committed).

## Evidence

`build/pipelines-evidence/` (not committed): `run-configure.sh NAME` runs
`configure/NAME/configure` under both shells and compares; the sources are
copies of the shared cache.

## Closed (2026-10-12)

A survey, and it is made: four upstream `configure` scripts give the same output and the same
files under Slop as under Bash, with the seven Slop fixes listed above (all on `main` since
v0.1.0) and `umask`.

What it found still in the way has its tasks: `umask`, `chmod` and `test -x` in
`tasks/20261006-120641-umask` (built on `core/file-modes-2`, not on `main`), which also took
this survey's remaining findings (a name for `config.guess`, the cost of `test` and `printf` as
programs, the three missing builtins); `exec PROGRAM` in `tasks/20261006-214244-process-exec`,
which keeps the list of uses above.
