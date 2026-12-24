# The documents send a kernel change to `npm run build:runtime`, which does not build the kernel

- STATUS: OPEN
- PRIORITY: 220
- TAGS: audit,build,kernel,docs,iteration

## State
Found by reading, 24 December 2026, at main e65e5edec; the same on round/0.1.12. Nothing is changed.

## The finding
Since da7987cd3 (15 December) the kernel is a seed: `scripts/build.sh:143-148` fetches
`DOLLY_SEED_KERNEL_*` from `config/source-pins.sh` and copies it to `dist/dolly.wasm`. It compiles no file of
`kernel/` and does not say so, nor does it compare the pinned kernel with this checkout's sources. The
checkout's kernel comes only from `npm run image -- kernel`, then `node scripts/pin-seed-kernel.mjs`, then
`npm run build:runtime`.

What still says otherwise:
- `docs/development.md:21`, the chart "What to run after a change": kernel C leads to
  `npm run build:runtime; npm run test:core`. Followed to the letter, the tests pass on the old kernel and
  the change was never compiled.
- `docs/development.md:9` "kernel and seed, in the pinned container"; `docs/sources.md:3` "a pinned container
  builds only the kernel"; `docs/sources.md:10` the same in its chart. `git grep` finds no container, Podman
  or Docker in `scripts/`, `config/` or `package.json`. The host tools list Podman or Docker and GNU Make;
  the first is needed by nothing in the core.
- `scripts/core-impact.sh`, the tool for weighing a core change: line 11 "none ... the kernel", and `kernel/`
  is in its `none` pattern (line 18), so it answers "Rebuilds: none". Since ae05d6f53 (22 December) a kernel change
  rebuilds every image: 365 of them that night. Its answer is the opposite of the truth for the case where
  the answer matters most. No document names the script; only its own header and tasks do.

Task 20261222-073914-stale-kernel-checkout-guard is about another part: scripts that accept an image of an
older kernel, and the sentence that a kernel-only change keeps every image. Its patch leaves the chart's
`build:runtime` step and does not mention `core-impact.sh`.

## Ways to reconcile
Recommended, together with that task's patch:
- One command for it, for example `npm run build:kernel`, which builds the kernel image, pins it and runs
  `build:runtime`; the chart names it. The kernel image itself builds in 8 seconds once `system-build` is there.
- `build.sh` says which kernel it serves, and warns when the kernel image in `dist/` or the staged
  `kernel.tar` is of other sources than the pinned one.
- `core-impact.sh`: `kernel/` and each host module's `kernel.c` go to "every image"; its header and the chart
  follow. Better still, let it ask `--plan` where the images are there.
- The container leaves both documents.

It rebuilds nothing. The others: only mend the documents.

## Done when
A changed line in `kernel/fs.c` that breaks a core test makes that test fail when the chart is followed, and
`core-impact.sh` says "every image" for it.

## State (25 December 2026, branch round/unlock)
`npm run build:kernel` is there, `core-impact.sh` answers "every image" for `kernel/` and a host module's
`kernel.c` or `ring.c`, and the container text is gone from both documents. Open: the check named under
"Done when" with a broken line in `kernel/fs.c`, and `build.sh`'s warning about a kernel of other sources, which I left out.
