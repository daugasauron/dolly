# Four libraries are built a second time inside another package's recipe

- STATUS: CLOSED
- PRIORITY: 60
- TAGS: audit,build,cleanup,parked

## State
Found by reading, 24 December 2026, at main 069e5a4c0 (the same on round/0.1.12). Not run. Nothing is changed.

## The finding
- **minizip-ng**: `demos/duckdb/Dollyfile-duckdb:37-43` builds from the same pin what `demos/tools/Dollyfile-minizip-ng` packages, with the same 13 options and one more, `-DMZ_LIB_SUFFIX=-ng`, which changes the file's name.
- **libwebp**: `demos/ladybird/browser-deps.slop` builds it from the same pin (1.6.0) that `demos/tools/Dollyfile-libwebp` packages.
- **libpng**: Ladybird builds 1.6.50 with the animated-PNG patch (`demos/ladybird/source-pins.sh:62-66`), the package is 1.6.59 without. A security fix in 1.6.51 to 1.6.59 reaches every program but the browser, the one that opens strangers' pictures. (No particular fix was looked up.)
- **ICU**: 68.2 for 0 A.D. (`demos/zero-ad/Dollyfile-icu`), 78.2 for Ladybird (`demos/ladybird/deps.mk`), both by a hand-written makefile of the same shape. The versions are each upstream's demand; the makefile could be one.

HarfBuzz is also there twice (15.2.0 for GTK, 14.1.0 in matplotlib's wheel), as matplotlib pins it: leave it.

## Ways to reconcile
Recommended: give the minizip-ng package the `-ng` name DuckDB wants if OpenColorIO, the package's one user, finds it too, else a symbolic link in DuckDB's recipe; let Ladybird use the libwebp package; raise Ladybird's libpng to the package's version when the patch for it exists. Rebuilds DuckDB, OpenColorIO and what stands on it, and Ladybird; no core.

## Done when
`git grep -l "cmake -S.*minizip-ng"` and the same for libwebp find one file each.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
