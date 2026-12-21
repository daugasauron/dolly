# amy removes the image packages

- STATUS: OPEN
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
