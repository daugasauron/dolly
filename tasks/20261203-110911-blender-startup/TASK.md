# Blender on Dolly's own libc does not start: `blender -b` prints nothing and keeps about three cores busy

- STATUS: CLOSED
- PRIORITY: 180
- TAGS: arch-06,blender,libc,round-2

Found in arch-06 round 1 (3 December 2026), the catalog on Dolly's own libc. Blender 5.3.0 builds
(its compile and install pass), then its recipe's check, `blender -b --python-expr 'import bpy,
sys, numpy; print(...)'`, never returns: twice it ran 45 minutes or more with no output and Chrome
at about 300% CPU, until the builder was stopped; with the check bounded and its output kept in a
file (`14016f108`), it ran the full 600 s and the file stayed empty. Its stdout is a file, so
Blender's banner would be block-buffered and lost when the bound kills it: where it stops is not
known. Round 1's last passes left Blender's closure out (`ROUND_EXCLUDE=blender`: blender,
voxel-flyover, blender-flyover, godot-voxel-flyover).

Ruled out on Donna against round 1's images (`default`, `cmake-build`): a C program whose three
threads spin while main calls `exit` ends at once; a oneTBB `parallel_for` then a normal exit ends
at once; Python 3 imports NumPy 2.5.4 and prints in seconds.

Read, not run: in a module host (`-rdynamic`) every futex wait of the libc goes through dso@0
(`__dolly_dso_wait`, `host/dso/process.mjs`'s `futexWait`), which answers `ENOTSUP` when the
process has no thread records; musl takes that as a wake, so such waits would spin. A threaded
`-rdynamic` program exports `__dolly_dso_threads` and `__dolly_dso_allocate` and so should have
the records; not checked for Blender.

Next: a Blender build whose check prints where it stops: `--log "*"` and `--debug` write through
CLOG to stderr, which is unbuffered, so their output survives the bound; run it beside round 2
(the build takes about five hours), or build Blender once in a scratch tree and probe it in a
session (a Chrome trace with V8's sampling, as the CPython spin was found).

Done when `blender -b` runs the recipe's check and the Cycles render in a round (round 3).

## Cause, 3 December 2026, 15:40 JST

Found on round 2's seed in `work/capture` (Blender built there without the rows that run it,
then sessions of `system` with the package composed in, Chromium):
- `blender --version` and `blender -b` with `bpy.data.objects` work (1 s, 6 s); `import numpy`
  in Blender's Python never returns. Blender is the one host of libraries here with threads that
  loads NumPy's extension modules with `dlopen`.
- A Chrome trace with V8's sampler (started once Blender runs; the frames named by Blender's
  exports, it links `-rdynamic`): the main thread is in `dolly_dlopen` → dso@0's
  `openDsoForThreads` → `awaitApplied`, which returns once every other thread has placed the
  library or waits in the host; three oneTBB workers spin in a loop that calls `syscall` and never
  enters the host; OpenEXR's threads wait in the host's futex wait (they do not hold it).
- oneTBB uses the futex system call when `SYS_futex` exists (`src/tbb/semaphore.h`):
  `syscall(SYS_futex, futex, FUTEX_WAIT_PRIVATE, comparand, nullptr, nullptr, 0)`, with `int`
  arguments that the libc's `syscall` reads as `long`s. On wasm64 a variadic `int` takes four
  bytes, so the operation read is the operation and the comparand together: with comparand 2 the
  call fails with ENOSYS (with longs, EAGAIN, as it should), every wait fails at once, and the
  workers spin. Measured in a session with a two-line C program.
- Reproduced without Blender: an `-rdynamic` program whose three threads spin on a yield that
  stays in the process hangs in `dlopen`; one whose spin enters the host loads at once.

Fix (`fix/round2-a`): `demos/tools/onetbb-futex-long.patch` passes the futex call's arguments as
`long`. The class (an `int` passed where a variadic callee reads a `long` or a pointer) is task
`varargs-int-pointer`. Blender and its closure build again on oneTBB with it.

## Verified, 3 December 2026, 16:46 JST

In `work/capture` (`dcbda58cb` with the oneTBB patch), oneTBB, `blender-deps` and Blender rebuilt
(72 min), the recipe's check and render rows run in a `system` + `blender` session in Chromium:
`blender -b` with `import bpy, sys, numpy` prints `check 5.3.0 dolly 2.5.4 ['Camera', 'Cube',
'Light']` in 6.3 s (it never returned before), `import numpy` alone takes 1.8 s, and the Cycles
render (4 samples, 10 %) saves `render.png` in 1.4 s. Round 2 leaves Blender's closure out: its
`python` no longer links into a program that embeds it (task `arch-06`). Round 3 builds Blender on a
`python` that keeps `libHacl_HMAC.a` (`fix/round3-a`); close this task when its rows pass there.

## Closed (2026-12-04, 08:04)

Round 3 (`round/seed-3`, `work/night-1201/build/round-seed3a-images-1.log`): Blender built in
4123 s (239 MB snapshot); its check printed `check 5.3.0 dolly 2.5.4 ['Camera', 'Cube', 'Light']`
and `blender -b --python /tmp/blender/render.py` wrote a non-empty `render.png` (the recipe's
`test -s`). `demos/blender/test/blender-browser.mjs` passed in Chromium (17.5 s) and Firefox
(19.1 s) in round 3's demo suite.
