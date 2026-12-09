# A recipe's FROM image keeps no image time: its files look newer than a tree restored from an earlier build

- STATUS: CLOSED
- PRIORITY: 180
- TAGS: bug,core,build


## State (2026-11-24)

Found and measured; nothing changed in the core. The Chromium stages carry an interim step in
their recipes (`demos/chromium/Dollyfile-chromium-net`, marked so) until this is decided in a
round, since it changes every image's inputs.

## What happens

`kernel/system-snapshot.c` gives every path an image keeps 1980-01-02 (`stamp_image_time`), "older
than anything a session makes: make rebuilds nothing for an image file". Only boot calls it
(`dolly_snapshot_prune`), "after every builder process has exited". So while a recipe runs, the
files of its `FROM` image (and of what it installs or copies) carry the time the builder
restored them, which is the time this build started.

A recipe that unpacks a tree an earlier image built, with the times that image's build gave it,
then has tools newer than the tree's outputs. Chromium's build names `rustc` as an input of
every Rust edge, and Ninja rebuilt base from its standard library up.

## Evidence

`chromium-net` (`FROM chromium-base`, which keeps its built tree as `/opt/chromium/base-tree.tar`;
its own recipe unpacks the archive and Ninja has nothing to do, tools and tree being of one
build). In the next stage, `ninja -d explain -n base` after unpacking:

    explain .../obj/build/rust/std/libstd.rlib: recorded mtime is older than input
    '../../../opt/rust-sdk/bin/rustc': 1795451001711000000 vs 1795462046709000000

The output's time is 2026-11-24 01:23:21, when `chromium-base` was built; rustc's is 04:27:26,
when this build of `chromium-net` started. Ninja then ran 3,062 of 4,468 steps, base's among
them, until the 6 GB slot ended it (`build/chromium-evidence/logs/image-chromium-net.log`, this
machine).

## Done when

A recipe sees its `FROM`, `INSTALL`, `USE` and `COPY` files with the image time, as a booted
image's are, and `chromium-net` builds on `chromium-base`'s tree without the interim step
(`/tmp/old-tools.py` in its recipe) and without rebuilding base.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 24 November. The Chromium port is paused (its tree archived on the build VM, 8 December).
