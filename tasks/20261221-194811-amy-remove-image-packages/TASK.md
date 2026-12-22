# amy removes the image packages

- STATUS: CLOSED
- PRIORITY: 100
- TAGS: amy,core

Found by Codex (22 December, three fresh 21g default zip boots; logs
~/dev/auto/codex/runs/overnight/pilot/base-a/run/dollyfile-*): `amy remove amy` is refused, but
`amy remove dollyfile` succeeds (2 files, 141,055 bytes, /bin/dollyfile among them), after which
`amy install dollyfile` and `amy install tmux` fail with "No such file or directory"; `amy remove
tzdata` works too. programs/commands/amy.c:513 (image_installs) protects only the literal INSTALLs
of /etc/dolly/Dollyfile, so packages the image holds through other packages or through FROM can be
removed. Same at 07e818911.

The desktop's package manager offers it in one click: demos/desktop/amy-gui/amy-gui.zig:442-444
gives every installed row a remove button (Codex confirmed).

/etc/dolly/image.manifest (written by the image build, and by page/runtime-worker.mjs:29 in the
browser) names exactly /etc/dolly/files/NAME for every package the image holds: on 21g, 787
memberships across 26 applications and 32 toolchains, none missing or extra; the largest manifest
2,237,850 bytes, under read_file's limit; the default image's 8 in a live Wayland boot.

Triage (22 December 04:48), corrected at 04:49: amy.c is not one of the seed's commands
(scripts/build.sh:125-138 maps programs/dollyfile.c and sha256.h; Dollyfile-system-build reads
cc, cxx, ld and the toolchain's, not amy.c; only Dollyfile-amy reads it), so its fix rebuilds 12 of
the 370 images (Codex: 274 s of their previous builds). It goes in 0.1.11's final round if Codex's
patch and regressions are ready before final-round merges (on fix/stability, the reviewed commit
pinned in final-round.sh); otherwise the next batch. A reload gives the session its image again;
whether an explicit save and restore keeps a broken /bin/dollyfile, Codex is checking.

Wanted (Codex's proposal, tested in a copy):
- image_installs by exact membership of the full record path in image.manifest, failing closed
  when the manifest cannot be read;
- the whole removal list checked before anything is unlinked;
- regressions: `amy remove dollyfile` and `amy remove tzdata` refused; `amy remove TEMP dollyfile`
  refused whole, leaving TEMP installed;
- amy-gui shows no remove for a package the image holds.

Separate, later: after `amy remove pi`, `amy install pi-dolly` says it is already installed (a
removed package's dependencies).

04:51, Codex (pilot/base-c/run/trace.tsv): an explicit save keeps the damage. X11 21g fresh, `amy
remove dollyfile`, save (exit 0, a 5,303,008-byte session 70e5974c…), restore: the same seven rows
(e77b9734…), /bin/dollyfile absent, `amy install tmux` exits 1 (no such file). Only a fresh boot
(eight rows, the engine back) recovers, losing the session. So it belongs in 0.1.11 if the patch is
ready in time; Codex is preparing the C change, its regression and private image runs.

04:57: Codex's patch (protect-image.patch, sha256 712ea753…) reviewed and committed on fix/stability
as 19a9bf128 (programs/commands/amy.c, test/amy-browser.mjs): the whole removal checked before any
unlink, each name installed and named once, refused when /etc/dolly/image.manifest records it,
nothing removed when the manifest cannot be read. Codex's evidence: amy and default rebuilt on a
private 21g, the amy test after a save and restore in Chromium and Firefox (both indirect removals
refused, a mixed batch intact, a missing manifest refused, a normal removal done); Donna on X11
refused the image's 8 names, 5 bad batches and 4 bad manifests. final-round now merges 19a9bf128
(merges cleanly with round/21 and the landing) and runs amy-browser 10x before the round. amy-gui's
remove button for image packages stays (amy refuses it); its polish is for later.

05:02, Codex's final verification: test/amy-browser.mjs whole in Chromium and Firefox, exit 0, all
16 named results checked, on both privately rebuilt 21g images; a fresh rehearsal of the queued
merge (19a9bf128 with 99e70de06) matched the 13 predicted pin changes and the 1,292 catalog
references. Its reach on 21g's site: 8 images with /bin/amy hold 202 package rows, of which the old
literal scan protected 91 (it missed 17 of 30 on pi-agent, 6 of 29 on desktop). Closed when the
final round passes with it.

Counts (Codex, 05:03): the fix's own effect is 13 recipes re-pinned (single-line digests). The 32
and 34 of the merged preview are the whole merge's (its pin refresh: 48 substitutions in 32 recipes
against the preview before pins; 34 recipe paths differ from f59de2e31, landing-home and
mojo-terminal among them), from selected hooks only.

Closed 22 December: in main and in 0.1.11; its tests passed 10 times alone and in the final round
(ca6ac9516: suites 173, gpu 50). amy-gui still shows the button, which amy refuses: tasks/20261221-170137-landing-followups.
