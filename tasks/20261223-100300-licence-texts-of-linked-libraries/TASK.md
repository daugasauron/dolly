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
