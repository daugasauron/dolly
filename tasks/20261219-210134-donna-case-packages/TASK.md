# Donna's case runner and Dolly's case files agree on packages

- STATUS: OPEN
- PRIORITY: 120
- TAGS: donna,tests,0.1.12

## State (2026-12-20 06:02)

Done in Donna (~/dev/donna, branch fix/display-terminal 5ce1986, after the pinned b7c618112):
`tests/cases.rs` `toolchain()` installs libdolly-display and libdolly-input beside workbench's
defaults, as `test/core-browser.mjs` does. All 19 case files pass under Donna against round 20.

Left, for the next core batch (test-only, under round 20 it would have restarted the round):
- `test/cases/toolchain.json` and `host-modules.json` carry a `packages` list (commit 36d96f257)
  that no Dolly test reads. Dolly's convention is that a case file's `hosts`/`packages` are what
  its browser test passes to `workbench` (cpp-dso, cc-package, zig-package). Make toolchain.json's
  `["libdolly-display", "libdolly-input"]`, read by core-browser.mjs's `workbench([], ...)`, and by
  Donna's `toolchain()` beside the defaults; drop host-modules.json's, with Donna's `host_modules()`
  composing workbench's defaults as `toolchain()` does.
- Pin Donna past 5ce1986 then.
- Donna's runner shows none of a failing step's terminal (the `shown` buffer stays empty, with or
  without display@0), so a failure names only its status; finding this one took exit-status bisects.

21 December, 15:58: held for Codex's tests-only change to Donna's case runner (its release audit:
the native conformance cases against round 21), which edits tests/cases.rs too; asked (tmux window
5) to fold this in or say when it lands. Main today: toolchain.json lists libdolly-display,
-input, -http and -upload; core-browser.mjs passes its own ["libdolly-display",
"libdolly-input"]; Donna's toolchain() lists its six.

## Done on branches (21 December, 16:20); left: Dolly's two tests 10x, then main

Codex's fixture change touches only Donna's tests/{common/mod,devices,dso,stack,threads}.rs, so
cases.rs was free. The convention taken is test/cases/README.md's, not the one above: a case file's
`hosts` and `packages` are its whole recipe (as cc-package, zig-package and touch use them), so
Donna's runner installs them as written and needs no copy of workbench's defaults. cpp-dso.json
still passes extras to workbench (Codex's dso fixture is in that file's runner; to align after it).
- Dolly fix/case-packages 29073aa0d: toolchain.json and host-modules.json name workbench's hosts
  (download, upload, http) and packages (transfer, curl, libdolly-download, libdolly-upload), the
  toolchain also libdolly-display and libdolly-input; core-browser.mjs and host-modules-browser.mjs
  compose them as written.
- Donna 7b8b7c9 on fix/display-terminal: toolchain() runs its file as written.
Checked: Donna's toolchain and host_modules pass against round 21's images (DOLLY a scratch tree:
night-1201's dist, the branch's test, host and programs); 11 more of its 19 cases pass, and 6 (process,
default, amy_programs, pager, amy_tools, man) fail the same with and without the change (amy's
package index and a fixture directory that scratch tree lacks).
Left: core-browser.mjs and host-modules-browser.mjs 10x alone in a tree with the images (after the
owner publishes 0.1.11, as night-1201 holds the release now), then fix/case-packages into main;
Donna's pin past 5ce1986 with the next core batch.

16:35, Codex's check (isolated checkout of 1dc5e597f with Dolly's four test files at 29073aa0d,
Donna 7b8b7c9 plus Codex's tests-only fixture patch; the full generated checkout pages,
amy-index.txt, dist and build/process-wrong-{call,start,memory,import}.wasm): all 19 of Donna's
cases pass (18 together, fs_growth alone, 16.095 GiB peak), the six above among them, which failed
only for want of those files in my scratch tree. The recipes composed from the case files are
byte-identical to the two workbench calls they replace; core-browser.mjs and host-modules-browser.mjs
passed once each in Chromium and Firefox. Codex runs 10 fresh isolated repetitions; with them,
fix/case-packages goes into main.

16:40: the 10x passed (Codex, 16:06-16:26 JST): node test/core-browser.mjs 10 times, then
node test/host-modules-browser.mjs 10 times, each alone, Chromium and Firefox, no retries: 20 exits
0, 40 engine passes (core pair 53.1-56.7 s, host-modules 59.2-59.6 s), over 1dc5e597f with exactly
29073aa0d's four files (their SHA-256 in the summary checked against the branch here).
Summary: /home/daug/dev/auto/codex/audit/lab/cases/summary.json (sha256 daeaaa9a10b747f3..., checked);
logs: /home/daug/dev/auto/codex/runs/audit-1221/scratch/stat-paircase1/confirm1/. All 19 native
cases and Codex's 11 fixture tests pass with Donna 7b8b7c9 + its fixture.patch.
fix/case-packages merged into main (396b3c27f). Left: Donna's pin past 5ce1986 (to 7b8b7c9 or after,
with Codex's fixture patch) in demos/donna/source-pins.sh with the next core batch, an image input.
