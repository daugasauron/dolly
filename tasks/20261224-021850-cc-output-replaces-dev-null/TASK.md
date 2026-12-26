# `cc -o /dev/null` replaces /dev/null with an ordinary file, and `cc -S -o -` writes a file named `-`

- STATUS: CLOSED
- PRIORITY: 270
- TAGS: audit,core,compiler,commands,filesystem,bug,parked

## State
Proven in Dolly, 24 December 2026 (Chrome, image `system` of `work/night-1201`, whose sources of these parts equal main's; `work/swarm/audit/scratch-A3/dolly-run.mjs`, result `dolly-run.log`): after
`cc -c m.c -o /dev/null`, status 0, `/dev/null` is a regular file of 533 bytes and no device; `echo written > /dev/null` then leaves 8 bytes in it.
Linking to it gives the same with 33,351 bytes. `cc -S -o - m.c` prints nothing and makes a file `-`, status 0. The round branch changes neither file.

## The finding
`cc -c`, `cc -S`, every link and `ar` write to a staged file in `/tmp` and end in `publish_file`
(`programs/compiler.cpp:1870`, called at 1956, 2052, 2062 and 2155). Its first line is
`std::rename(staged, output)`. Nothing asks what `output` is.

- `cc -c x.c -o /dev/null` renames the object over the device. The kernel allows it: `__dolly_sys_renameat2`
  (`kernel/fs.c:966`) refuses to replace a directory with a file and asks nothing about a device, so it takes
  the device's name away and gives it to the object. `/dev` is made with mode 0555 (`kernel/fs.c:1227`), but
  modes are not checked, on purpose. From then on `/dev/null` in that session is a file: it holds what is
  written to it, uses the kernel's memory, and `cmd < /dev/null` reads an object file or the last program's
  output. Nothing prints an error, and only a new session brings the device back.
- `-o /dev/null` is what configure scripts, Makefiles and agents write to ask "does this compile?". It is in
  this tree: `demos/zero-ad/engine.patch:1379` (0 A.D.'s premake) runs `cc ... -c mozdebug.c -o /dev/null` in
  the build, and task 20261125-040503-large-program-memory measured with `cc -x c -c - -o /dev/null`.
- `cc -S -o - x.c`, the usual way to look at the assembly, makes a file named `-` in the working directory
  and prints nothing, with status 0. Clang writes to standard output. `-E -o -` is right, since `preprocess`
  hands the name to the front end.

Clang renames its temporary file over the output only when that is a regular file or absent, and writes
straight to anything else.

The rest of `publish_file` is a copy for a rename that fails, "WasmFS cannot rename across every backend
boundary". WasmFS is gone and the kernel's rename knows one filesystem, so 40 lines serve no case. On
`-o DIRECTORY` they run `std::remove(output)`, which deletes an empty directory of that name and puts the
object in its place.

`rm /dev/null` and `mv x /dev/null` do the same damage by hand. As on Linux for root, but here everybody is root.

## Ways to reconcile
Recommended, both halves:
1. The kernel refuses to unlink a device, rename one, or rename over one (`EPERM` or `EBUSY`) for processes: a few
   lines in `kernel/fs.c`. No program has a use for it, and it protects every program that stages and
   renames, not only `cc`. This borders on A1's area; the cause is in both.
2. `publish_file` renames when the output is a regular file or missing, copies the staged bytes to standard
   output for `-` and into the opened file for anything else that is not a directory, and otherwise reports
   the rename's error. The fallback goes.

The second alone reaches the seed's compiler (every image, and it takes effect a round later). The first is
the kernel (every image, once) and helps at once.

## Done when
After `cc -c x.c -o /dev/null`, `cc x.c -o /dev/null` and `rm -f /dev/null`, `test -c /dev/null` holds and
`cat /dev/null` prints nothing; `cc -S -o - x.c` prints assembly.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
