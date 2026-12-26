# Whoever links `-lwhitney` gets the whole Mojo compiler

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: mojo,packages,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

For the core round after this version. Nothing built or tried yet: sizes are measured, the rest is read from the recipes.

- **What was to be done.** Give a visitor an image in which `cc sketch.c -lwhitney -ltina -lmojo-rt -lmojo-gpu -lm` works: glass, live,
  talk, light. Their programs are C; nothing in them calls `mojo`.
- **What stops it.** `libmojo-rt.a` is made in the package `mojo` and `libmojo-gpu.a` in `max`, and `max` installs `mojo`. So
  `live-build`, `glass-build` and `light-build` say `INSTALL Dollyfile-max` (`talk-build` gets it through `live-build`) and bring 97 MB of
  compiler for two archives.

### Measured, 25 December, 16:47, the packages in `serve-17-scene/dist`

| | in memory | download |
|---|---|---|
| `mojo` | 96.9 MB (`/usr/bin/mojo` 93.1, `std.mojoc` 3.5) | 22.1 MB |
| `max` | 5.5 MB (`max.mojoc` 1.35, `layout.mojoc` 1.30, `libmojo-gpu.a` 2.35) | 2.8 MB |
| of both, what linking needs | about 2.4 MB | about 0.04 MB, and the package's own record |

### Way

1. **A package `mojo-runtime`**: `FROM /Dollyfile-system-build`, `USE /Dollyfile-libdolly-gpu`; `runtime.c` and `entry.c` move there from
   `Dollyfile-mojo`, `gpu.c` (some 1,400 lines) from `Dollyfile-max`, unchanged. It exports the libraries `mojo-rt` and `mojo-gpu`. Both
   sources include only libc's and Dolly's headers, so it doesn't need the compiler to build.
2. `mojo` installs `mojo-runtime` and keeps `modular.cfg`; `max` keeps its two packages of Mojo and gets the archives through `mojo`.
3. `glass-build`, `live-build` and `light-build` say `INSTALL mojo-runtime` instead of `max`; `talk-build` follows. `rise-build`, `play`,
   `splice`, `padu`, `pi-gpui`, `imgui-whitney` and `ladybird-whitney` only `USE max`, so their visitors save nothing; with `USE mojo-runtime`
   their build has less to unpack. `whitney` itself still needs `max`, for its build only.

One package and not two, since whitney always needs both archives.

### What it saves

| image | download | memory |
|---|---|---|
| glass, live, talk, light (each) | about 24.8 MB less | about 100 MB less |
| an image with `mojo` but without `max` | nothing; `libmojo-gpu.a` comes on top: 0.03 MB | 2.4 MB more |
| everything else | nothing | nothing |

`cc` stays in these images (30.5 MB download, 122 MB in memory): they compile C.

### What it rebuilds

Not the seed, not `mojo-compiler`. `mojo` and `max` anew, and what stands on them: on `swarm/mojo-production` 27 recipes, `whitney`, `cher` and
its images, `tina-mojo`, `ladybird-whitney`, `padu` and `pi-gpui` among them. A new `mojo.tar.gz` rebuilds the same 27 and the compiler:
**in one round with a compiler change it costs almost nothing more.**

Afterwards a change to `gpu.c` still rebuilds all of them, since `mojo` installs the archives.

### To check in the first build

- `libmojo-gpu.a` is then always there, where `modular.cfg` (`shared_libs_artmb`) now finds it only with `max`. A Mojo program that uses no
  graphics must still ask the page for nothing: its host modules before and after must be equal.
- The two archives' members are the same bytes as before.

### Done when

`amy info mojo-runtime` shows under 3 MB; in the image `live`, `mojo` is not found, a change of `garden.c` still compiles and draws, and its download
is 24 MB smaller; Mojo's, tina's and whitney's tests pass.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
