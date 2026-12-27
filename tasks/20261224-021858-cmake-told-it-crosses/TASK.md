# 44 CMake builds are told they cross-compile, though they run on the machine they build for

- STATUS: CLOSED
- PRIORITY: 130
- TAGS: audit,build,cleanup,parked

## State
Found by reading, 24 December 2026, at main 069e5a4c0 (the same on round/0.1.12). Not run. Nothing is changed.

## The finding
44 files (43 recipes and Ladybird's `browser-deps.slop`) pass `-DCMAKE_SYSTEM_NAME=Dolly -DCMAKE_SYSTEM_PROCESSOR=wasm64`. CMake knows both by itself: its `uname` says Dolly (`demos/cmake/Dollyfile-cmake:84`) and `Platform/Dolly.cmake` is installed. Setting
the name by hand has one effect: CMake sets `CMAKE_CROSSCOMPILING` to true (its `CMakeDetermineSystem.cmake:174-175`), so `try_run` checks do not run and a project may skip or guess what it would have measured, or want a second, native build of its own tools.

The other CMake recipes leave it out, two of them because it fails: Tesseract ("a native configure (no CMAKE_SYSTEM_NAME, which would make it a cross build)", `demos/tesseract/Dollyfile-tesseract:26`) and Qt (tasks/20261125-045228-qt, which would else not build its own `moc`). Lua, Neovim, OpenBLAS, LLVM and
Mojo also go without. So there are two conventions, and the common one, copied from recipe to recipe, is the one that is wrong.

Which of the 44 come out different is not known: none was compared.

The same recipes also repeat `-DCMAKE_INSTALL_PREFIX=/usr` (44 times), `-DCMAKE_BUILD_TYPE=Release` (52) and `-DCMAKE_INSTALL_LIBDIR=lib` (34).

## Ways to reconcile
1. Recommended: drop the two defines from all, in a round, and compare each package's files before and after; what changes is the finding's worth. The three repeated defaults can go into `Platform/Dolly.cmake` (prefix and library folder) and the build image's environment (`CMAKE_BUILD_TYPE`), which CMake reads.
   Rebuilds the CMake package and all built with it; no seed.
2. Set `CMAKE_CROSSCOMPILING` false in the platform file: fewer edits, but it hides the contradiction, and CMake warns that it is set by hand.

## Done when
`git grep -l CMAKE_SYSTEM_NAME=Dolly -- demos` finds nothing and the packages' tests pass.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
