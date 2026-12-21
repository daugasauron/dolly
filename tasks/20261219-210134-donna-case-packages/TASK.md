# Donna's case runner and Dolly's case files agree on packages

- STATUS: OPEN
- PRIORITY: 120
- TAGS: donna,tests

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
