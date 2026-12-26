# Seven READMEs under demos/ say what the code no longer does

- STATUS: CLOSED
- PRIORITY: 80
- TAGS: audit,docs,parked

## State
Found by reading, 24 December 2026, at main f238e231c (code as 069e5a4c0; the same on round/0.1.12). Not run. Nothing is changed. About two thirds of the READMEs were read whole, the rest in part. Every image a README names exists. Not repeated: Slop and `configure` (20261224-021859), `File::lock` and the 32 threads (20261224-021907), `docs/` (20261224-022220).

## The finding
- `demos/desktop/README.md:120-122`: "Ladybird draws with GSK's cairo renderer: GTK finds no GL". Ladybird is the Qt front end (`demos/ladybird/Dollyfile-ladybird:12,21,52`); it has no GSK.
- `demos/gtk-apps/README.md:99-102`: "Ctrl+V is not a key here … X's CLIPBOARD selection and the page's clipboard do not meet". On the desktop they do: `demos/desktop/Dollyfile-desktop:1210` starts `x11-clipboard`, and `demos/x11/README.md:30` says a paste
  arrives as Ctrl+V.
- `demos/python/README.md:76`: numpy 2.5.4. It is 2.5.5, as line 11 and `Dollyfile-numpy:18` say.
- `demos/classicube/README.md:37`, `demos/javascript/README.md:34`, `demos/local-llm/README.md:164`: files "in WasmFS". The filesystem is the kernel's own (`kernel/fs.c`). The comments at `include/dolly/runtime.h:106` and
  `kernel/process-kernel.h:157,185` say WasmFS too.
- `demos/whitney/README.md:9`: "its damaged rows written to its frame file" on either path. On the GPU the window's buffer is its surface and no rows are written (`demos/tina/tina/shown.mojo:1-3,59-64`).

## Ways to reconcile
Recommended: mend the lines; the README edits rebuild nothing. The two header comments wait for the next core batch, since touching them rebuilds.

## Done when
The lines named are gone or true.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
