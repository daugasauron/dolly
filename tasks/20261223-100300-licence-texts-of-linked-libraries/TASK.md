# Seven published images lack the licence texts of libraries linked into them

- STATUS: OPEN
- PRIORITY: 80
- TAGS: npm,licences,release

- Every upstream program has its own text in its image, but not every library linked into it. In v0.1.11's packages `ladybird` holds Qt
  (LGPL-3.0) and FFmpeg (LGPL-2.1) and `ladybird-whitney` FFmpeg, without saying so; `pi-gpui`, `pillow`, `icewm`, `shared-mime-info` and
  `imgui-whitney` lack others. Found by swarm agent 05, by reading recipes and images, not by a lawyer.
- `swarm/company-licences` (2bb130bc1) adds the texts to the seven recipes, a `LICENCES.md` to each npm package, the runtime's own texts,
  and a check, `test/licences.artifacts.mjs`, that fails on six of the seven as built now. It does not see what comes from an image's
  base stage. Not built yet: about 80 minutes, 58 of them Ladybird.
- The owner decides: the texts of musl, mimalloc and Dolly inside `core` as well (215 images, so a core round); Pi's npm packages
  whose authors ship no text; what a company is told about LGPL libraries linked statically.
- Done when the seven images carry their texts, the check passes, and a published package holds its `LICENCES.md`.
- 23 December, 11:20: six of the seven are built with their texts, `ladybird-whitney` is building; none has been run in a browser yet.
  Merging the branch into `swarm/next-0.1.12-keys` gives no conflict and rebuilds 35 images, about two hours one after another;
  into `swarm/next-0.1.12-office-npm` one conflict, a pin, and 36 images.
- The check now follows `FROM` for libraries a recipe names itself; not what CMake, Meson or configure finds.
- Two more without their texts, left for a later batch: `desktop-file-utils` (GLib) and `xkbcomp` (three X libraries; rebuilds the X server).
- 23 December, noon: `swarm/company-licences` (b8835662c): all seven built with their texts, the check passes, and each program's own test
  passed once in each browser. In that partial tree 28 of 33 artifact checks pass; the other five need all images up to date, so they are
  proven only in a full set. `swarm/next-0.1.12-full` (office version, licences, the new shared-mime-info address) is being made for that.
