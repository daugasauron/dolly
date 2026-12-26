# nested demo recipes are never pinned

- STATUS: CLOSED
- PRIORITY: 100
- TAGS: 0.1.12,round

Found by Codex (22 December, rehearsing 0.1.11's final merge): scripts/recipe-files.mjs stops at
demos/DEMO, so a recipe nested deeper, demos/personas/interview/Dollyfile-interview (the npm
interview persona, not a catalog image), is never pinned again by the round. After the final
merges, docs changed, then dolly-docs, then pi-dolly, while the interview still asked for the old
pi-dolly; dolly-build.mjs:259 rejects such a stale pin when the npm package builds. The round's
suites skip the interview (exit 77, no image built), so nothing caught it. Earlier in 0.1.11 its 13
pins were refreshed by hand (624a1a10c).

For 0.1.11: work/night-2026-12-09/refresh-interview-pins.mjs (each FROM/INSTALL/USE/COPY digest
from the named file) runs in the final round after its build stages; a commit, then the build
stages again so the chain holds.

Wanted: the round pins every recipe the repository holds, nested ones included, without making
them catalog images (no extra image dependencies), and a test that fails on a stale nested pin.

Scope (Codex, 22 December 04:01): pin a nested project only when it targets the release being
pinned. Of the six projects outside the catalog, interview targets 0.1.11; analyst, classroom, coder
and office target 0.1.10, and demos/pi/data-pi targets 0.1.5: writing current pins into those would
break their own version contracts. Tonight's helper touches only the interview. Codex verified it on
a disposable merged tree: --check 13 pins, 1 stale, exit 1; the refresh changes exactly line 29; then
13/0 twice, the bytes equal to Codex's own parser.

Closed, 27 December 2026. Not done: the nested projects left with the demos the owner dropped, but data-pi, which names 0.1.5 on purpose.
