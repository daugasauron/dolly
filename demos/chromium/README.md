# Chromium

An attempt to build Chromium inside Dolly from its release archive, a component at a time, and to
run it there. The plan, its measurements and what is done are in
`tasks/20261121-053435-chromium`; this page says what exists.

## Images

- `gn`: GN, which writes the Ninja files of Chromium's build and of other projects.

## Sources

Every component comes out of one pinned archive, Chromium's release without its test data
([`source-pins.sh`](source-pins.sh)): 7.6 GB unpacked, so
[`prepare-component.sh`](prepare-component.sh) unpacks the directories a stage builds and applies
that component's patch.

## GN

[`Dollyfile-gn`](Dollyfile-gn) builds GN by its own build (`gen.py`, then Ninja).
[`gn-dolly.patch`](gn-dolly.patch) adds Dolly where GN lists the systems it knows, and starts the
program of `exec_script` with `posix_spawn`, since Dolly has no `fork`. `host_os` is `dolly` and
`host_cpu` is `wasm64`. [`test/amy-cases.json`](test/amy-cases.json) installs it in a session and builds a project with it.
