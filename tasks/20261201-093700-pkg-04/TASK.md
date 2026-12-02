# Autoconf's configure never runs under Slop inside Dolly: seven builds are configured on the host in Podman

- STATUS: OPEN
- PRIORITY: 230
- TAGS: audit,slop,bootstrap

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

## State, 2 December 2026, 22:40 JST: configuring inside, after Dolly's own libc (round 2)

Round 1 (arch-06) showed what configuring in the Emscripten container costs now that programs
link Dolly's own libc: OCaml's configure found Emscripten's `<xlocale.h>` (stated away,
`da2f226d1`), and CPython's `pyconfig.h` says several functions Dolly's libc has are missing
(`getrandom`, `sem_timedwait`, `copy_file_range`, the list in arch-06's 22:05 section) and
assumes aligned access (stated, `0ae4e55f4`). Seven recipes configure outside: zsh, Emacs,
Emacs with GTK, OCaml, CPython, libffi and the core's make. The owner (2 December): improve every
recipe the new libc benefits.

Plan, for round 2 (built against round 1's images, which give the sessions a dist of the new
libc):
1. The build triplet once, in the core, as distributions do it: GNU config's `config.guess` and
   `config.sub` at a pinned commit with a small patch naming Dolly (`uname -s` Dolly, `-m` wasm64:
   `wasm64-unknown-dolly`, the compiler's own triple), installed as `/usr/share/misc/config.*`;
   a recipe copies them over its tarball's before `./configure`. No recipe claims Linux,
   Emscripten or `none`.
2. Each of the seven recipes configures inside, with only the answers that state policy (what
   never succeeds in Dolly) kept in its site file; its tree compared against today's outside
   configuration, and the differences checked.
