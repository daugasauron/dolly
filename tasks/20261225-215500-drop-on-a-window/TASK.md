# A dropped file does not reach the window it was dropped on

- STATUS: OPEN
- PRIORITY: 120
- TAGS: core,input,upload,cher,desktop

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

- STATUS: OPEN
- PRIORITY: 120
- TAGS: core,input,upload,cher,desktop

### State
Not started; it needs a change of `input@0`'s contract, so a core round.

### What is missing
A file dropped on Dolly is put into `/workspace` by the image's own `upload` (`host/upload/drop.mjs`), or answers the program that
waits in the upload dialog. No program learns where on the picture it was dropped, nor that it was. In cher and the house a visitor expects the
window under the pointer to open the file, as SDL (`SDL_DROPFILE`), winit (`DroppedFile`), Godot and GTK programs do on a desktop.

### A way
One record type of `input@0`, sent once the file is in: x and y as a pointer's, and the file's path. A path is up to 4096 bytes and a record's
data 88, so the path goes the way a paste does (a buffer beside the ring), or the record names a file that holds the path. A program without
the lease gets none. The notice on the page can then offer to open the file too, which today it cannot: the page has no way to start a
program in cher.

A record by file also closes a rare gap of today's way: between the start of `/bin/upload` and its request another program's request may take
the dropped file. The page then says that it could not be written, though that program has it; and should that transfer end first, the started
`upload` finds nothing offered and opens the picker.

### Done when
A file dropped on a window of cher is opened by that window's program if it takes files, and stays in `/workspace` otherwise; tested in
Chrome and Firefox.
