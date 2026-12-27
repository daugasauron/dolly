# round commit_pins takes any staged file

- STATUS: CLOSED
- PRIORITY: 100
- TAGS: 0.1.12,round

Found by Codex (22 December, in a private fixture), after a stray index on main took 63 files into a
task commit (0058504c3, corrected in ef5a5e46e): scripts/round.sh's commit_pins adds the recipes and
source-pins.sh, then refuses only a status line that is not `M  `; a file staged before the stage
(any path, modified) passes and is committed as "pinned". The live round's seed commit
(09cba49e0..f59de2e31) was clean: two SOURCE digests only.

Wanted: commit_pins commits only the paths it pins (the staged set checked by path:
`git diff --cached --name-only` against Dollyfile and source-pins.sh), refusing anything else staged,
with a fixture test (an unrelated staged file makes the stage fail).

Closed, 27 December 2026. In the release (round/unlock): `commit_pins` adds recipes and `source-pins.sh` alone and refuses a stage that changed anything else.
