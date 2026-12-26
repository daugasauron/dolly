# What it would take that a file is unpacked when it is first opened

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: kernel,performance,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

From R5, 25 December, by reading at round/speed. An answer only: nothing built, nothing measured beyond the sizes, no change proposed for this round.

**Today.** An image is a list of packs, each gzip, each with a digest over its whole content. A start streams all of them into kernel memory, and every
file's bytes lie there from then on: `system` 3,290 files, 135 MB (35 MB packed, 16 packs), `cher` 272 MB (75), `python-data` 289 MB (76, 63 packs).
The largest single pack is 96 MB (`system`, `python-data`) and 144 MB (`cher`).

**What is there already.** The kernel has a file whose bytes stay outside it: `INPUT` in `kernel/fs.c`, for a build's input images. A read copies an
8 MB window through `env.dolly_build_input_read`, which the Worker answers at once from bytes it holds. So the kernel's half is known ground.

**What is missing**
1. **An answer within the call.** The kernel's read cannot wait for a promise, and the browser's unpacker (`DecompressionStream`), its fetch and its
   Cache all answer by promise. Either a second Worker unpacks while the kernel's waits on a shared word, which stops every program for that
   long, or an unpacker in Wasm runs in the call.
2. **Packs that can be read in parts.** A file cannot be taken from the middle of a gzip stream, so the first open would unpack its whole pack, up to
   144 MB. It needs small packs or independent blocks, and with them a digest for each: today a byte is used only after its pack was checked, and that must stay so.
3. **A table of files first.** Names, sizes and places have to come before the bytes, as records without content; the snapshot's format changes, and every image is sealed again.
4. **A first write** turns the file into an ordinary one (copy, then write). `mmap`, `exec` and a snapshot of the session must go through the same read.
5. **The network goes away.** Now a started image needs nothing more. Then an open could fail with EIO, unless all packed bytes are fetched anyway, and only the unpacking is late.

**What it could bring.** Memory: the unpacked size less what a session opens (not measured how much that is). Time to the prompt: not measured either. That number
decides, and it is cheap to take: count the bytes of files opened in ten minutes of `cher` and of `python-data`, and time the unpacking alone in a start.

**The smaller step, if the measurement speaks for it:** keep the packed bytes in the Worker (75 MB in place of 272), fetched and checked as now, and unpack
small packs in the call. That avoids 5 and the wait on the network in 1; 2, 3 and 4 remain. It changes the snapshot's format and the kernel: a round of its own.

### Measured on 26 December 2026: the creature

One run in Chrome on the PC (/proc/memory and the renderer's smaps), read by the demo's agent.

- The page's process holds 2.0 GB when the clay stands. Dolly's files are 428 MB of it, and 635 MB once
  the abbey's two packs (130 and 84 MB) are there.
- A deleted file gives the tab nothing back: `kernel/malloc.c` is built with MORECORE_CANNOT_TRIM and a Wasm
  memory cannot shrink. The room only serves the next file.
- The packs would gain nothing from this task as they stand: the demo's page fetches them and writes them in
  through a console (`bring()` in the demo's `public/main.mjs`). They would have to be a package's or an image's files.
- Godot opens its pack anew for each resource and reads that part (`core/io/file_access_pack.cpp`), so it suits
  reading in pieces. An executable is read whole at its start.
- `20261005-214159-large-packages` rejected files fetched at the first read, since a read can then fail with a
  transport error. Packed bytes fetched and checked as now, and kept in the browser's cache or the Worker, avoid that.

Done when, for this demo: its page at the clay holds the packs' 214 MB less than on 26 December, measured the same way.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
