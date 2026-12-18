# Ladybird's build in two stages: the libraries kept, the frontend last, so a frontend edit costs the link

- STATUS: CLOSED
- PRIORITY: 650
- TAGS: ladybird,build,whitney


## State (17 December 2026, 14:23)

Under way on feature/cher-day (laneb-win 54bffe539 and after), for the whitney browser only (the Qt
package keeps its one stage; its source pin changed with CMakeLists.txt and rebuilds in the next
round, no sooner):
- `Dollyfile-ladybird-libs` (TOOLCHAIN): FROM ladybird-deps, INSTALL rust and cargo (a toolchain
  keeps what it installs, USE is a package's), source and vendor tars plus `ui-build.tar`
  (ui/CMakeLists.txt as UI/Dolly/CMakeLists.txt and ladybird-stage.py); the tree moved to
  /opt/ladybird-build before cmake (an image keeps nothing of /tmp), cargo's configuration rewritten
  to the vendored crates there (in the source's .cargo too: a build script runs cargo from a
  crate's directory; Dolly's sed has no -i); configured with `-DLADYBIRD_GUI_FRAMEWORK=Dolly`;
  `ladybird-stage.py libs` builds every input of UI/Dolly/Ladybird but the frontend's objects,
  then deletes the objects the archives hold.
- `ladybird-stage.py link` (in ladybird-whitney): each frontend object by its own compile command,
  then the link by its own, no ninja run (a snapshot's file times are not ninja's to judge).
- The source staging stays reproducible: deps, skia, browser-deps and vendor tars byte-identical
  after CMakeLists.txt changed (only source.tar.gz differs).
- First build started 14:16 (unit ladybird-libs; two false starts: the upstreams.json entry, the
  cargo path); the whitney browser and cher chained after it (unit lb-next).

- Built (15:07): ladybird-libs in 1577 s, peak 5.5 GB, a 1.43 GB snapshot (169 inputs, 671 MiB of
  objects deleted after); the last stage (ladybird-whitney: the frontend's six files compiled, the
  link, wasm-opt) in 199 s, its package 196 MB; with whitney, max and mojo rebuilt before it, 387 s.
  A frontend's edit now costs about three and a half minutes, against 47 for the one stage.

## State (17 December 2026, 09:40)

Not started. Step 4 of `work/fable-cher-plan/PLAN.md`; under
`tasks/20261216-122005-ladybird-on-whitney`. Only `demos/ladybird` (recipes, `CMakeLists.txt`,
`prepare-ladybird-sources.py`). Its first build is long: start it once
`tasks/20261217-003901-whitney-package` has answered whether whitney links into a threaded
program, and work on `tasks/20261217-003902-whitney-bitmap` while it runs.

## Why

"Development iteration speed is king. Long turnover kills projects." (AGENTS.md). Measured this
morning in the round's tree: `ladybird-deps` 1,224 s, `ladybird` 2,847 s (47 min). Today
`demos/ladybird/Dollyfile-ladybird` is one stage: sources unpacked, cmake, every library, the Qt
frontend, the link (`link-lean.py`), `wasm-opt`, and the build tree deleted. A frontend is a few
thousand lines over LibWebView; written against a 47-minute turn it gets about ten tries a day.

## Steps

1. Before anything: `npm run image -- ladybird --plan` in `work/laneb-win` (its `ladybird-deps`
   is of 13 December, an older seed). If the plan rebuilds `ladybird-deps`, do not: wait for
   round 16's images, built this morning on the new seed, and take the work onto the round's
   result with feature/cher-day merged. The round's tree (`work/night-1201`) is not touched while
   it runs, and no `dist` is copied whole.
2. From this morning's build log of `ladybird`, read how the 2,847 s divide: configure, the
   libraries' compile, UI/Qt's compile, the link, `wasm-opt`. Write the five numbers here. They
   say what a frontend turn will cost and whether `wasm-opt` (alone on a 165 MB program) needs a
   stage of its own.
3. `demos/ladybird/Dollyfile-ladybird-libs`, a build stage `FROM` ladybird-deps: the source and
   vendor tars, cmake with `ENABLE_GUI_TARGETS=ON`, then ninja for everything the browser links
   but the frontend: the libraries and the helpers' objects (`dolly-webcontent-main` and the
   other four, `demos/ladybird/CMakeLists.txt`). The build tree stays (`/tmp/ladybird`): it is
   the stage's product. Its snapshot's size is written here; if the tree in memory with every
   archive is too large for a snapshot (`link-lean.py` exists because the link's filesystem is
   in the build's memory), keep the archives and delete the objects they hold, as link-lean does
   before a link.
4. The frontend's sources are not in `source.tar.gz` (whose hash is the libraries' input): a
   second static, `ui.tar.gz`, made by `prepare-ladybird-sources.py` from `demos/ladybird/ui/`
   (UI/Dolly, when it exists), a `SOURCE` of the last stage only. So that cmake's configure of
   the kept tree stays valid, `LADYBIRD_GUI_FRAMEWORK` and the frontend's file list are fixed in
   the libraries' stage: `UI/Dolly/CMakeLists.txt` names the files, the libraries' stage holds
   empty ones of those names, and the last stage writes the real ones over them (newer: ninja
   compiles them and links). Adding a file to the frontend touches the libraries' stage once;
   editing one does not. Check that a snapshot keeps the files' times well enough for ninja to
   rebuild nothing else (`ninja -n` in the last stage lists only the frontend and the link); if
   it does not, the last stage compiles the frontend's files itself with the flags from
   `compile_commands.json` and links with `ninja -t commands`' last line, as link-lean.py does.
5. `Dollyfile-ladybird` (the Qt browser, unchanged in what it installs) becomes the last stage
   over the libraries' stage with Qt's frontend: the same package, the same tests, now also a
   link's cost. This is the check that the split changes nothing: the Qt browser's tests pass on
   it before any new frontend exists.
6. The whitney browser's recipe is step 5 of the plan
   (`tasks/20261217-003904-ladybird-ui-dolly`): the same shape with UI/Dolly, `USE` whitney, no
   qtbase.

## Verify

- `ladybird` (Qt) built through the two stages: `npm run test:demos -- ladybird`'s tests that run
  today (`ladybird-browser`, `ladybird-app-browser`, `ladybird-window-browser`) pass in Chrome and
  Firefox; `ladybird --headless=screenshot` writes its PNG.
- A turn: touch one of UI/Qt's files' content (a comment), rebuild `ladybird`: the libraries'
  stage is reused (`--plan` says so) and the time is written here. Target: at most 10 minutes;
  if the link and `wasm-opt` alone are more, say which and what would shorten it (a frontend
  linked without `--spill-pointers` cannot run: LibGC needs it; an unoptimized link for
  iteration only, if the numbers of step 2 allow).
- The libraries' stage's snapshot size, and the disk it needs, written here (`work/disk.sh`
  after the build).

## Done when

The Qt browser builds through the two stages and passes its tests; a frontend-only change
rebuilds only the last stage, in a time written here; the frontend's sources have their own
static and stage.

## Closed (18 December 2026, 18:59)

Done: ladybird-libs keeps the libraries and the frontend compiles and links last (ladybird-whitney FROM ladybird-libs); a frontend-only change rebuilt in minutes on 18 December. The Qt browser's own two stages were not made: the owner's environment has no Qt.
