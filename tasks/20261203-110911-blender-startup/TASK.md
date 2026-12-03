# Blender on Dolly's own libc does not start: `blender -b` prints nothing and keeps about three cores busy

- STATUS: OPEN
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

Round 2 (`round/seed-2`): when the check fails, the recipe runs `blender --version` and a start
with `--log '*' --log-level trace` (Blender 5.3's flags), each bounded, their output in the build
log: no line at all places the stop before Blender parses its arguments.

Done when `blender -b` runs the recipe's check and the Cycles render in round 2.
