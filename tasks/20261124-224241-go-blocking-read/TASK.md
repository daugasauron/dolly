# Go on Dolly: a goroutine blocked reading a pipe stops every goroutine

- STATUS: CLOSED
- PRIORITY: 60
- TAGS: go,chromium,0.1.9

A Go program on Dolly is one thread (`demos/go/README.md`, "Limits"). A read of a descriptor
that is not in the network poller is a blocking system call, and with one thread nothing else
of the program runs until it returns.

**Measured** (2026-11-25, a Chrome session of `system` with `go`; the Chromium task's
`build/chromium-evidence/goprobe`): a goroutine reads `os.Stdin` while `main` prints a tick
every 100 ms; `sleep 3 | ./probe` prints `read 0 EOF` after 3 s and only then the five ticks.

**What it stops:** esbuild's service mode, which its JavaScript API runs (`esbuild --service`):
one goroutine reads requests from stdin while others answer. DevTools' `scripts/build/esbuild.js`
(Chromium's inspector overlay, which Blink's resources need) uses that API under Janis, and its
build never returns; the CLI on a pipe (`echo … | esbuild --loader=ts`) and the service's
handshake work. Dolly's `esbuild` is v0.28.2, the version DevTools' esbuild package pins.

**Done when:** a goroutine blocked reading a pipe or a terminal lets the program's other
goroutines run (the probe's ticks come before its read's end), and esbuild's JavaScript API
builds a module under Janis with Dolly's `esbuild` as its binary.

A shape, read from the port and upstream but not tried: the port's poller (`netpoll_dolly.go`)
is level triggered on `FD_POLL`, which needs no `O_NONBLOCK`. So `os.newFile` on Dolly could
make pipes, FIFOs, terminals and sockets pollable without changing their flags (an inherited
terminal stays blocking for the shell), and `internal/poll`'s `FD.Read` and `FD.Write` on
Dolly wait for readiness (`pd.waitRead`, `pd.waitWrite`) before the system call, which then
does not block. It rebuilds `go-sdk`, `go` and every image Go builds (`esbuild`, `rclone`).

**Why it matters for Chromium:** the platform stage's closure needs the inspector overlay
(Blink's public part's resources), so the stage cannot build until esbuild's API runs.

## Done (2026-11-25, 08:30)

The shape above, in `demos/go/go-1.27.3-dolly.patch` (`os/file_unix.go`'s `newFile`, and
`internal/poll`'s `waitBlocking` in `fd_wait_dolly.go`, a no-op elsewhere). It cross-builds
natively for dolly/wasm64 (`make.bash`, 82 s). In Dolly: `go-sdk`, `go`, `go-build`, `esbuild`
and `go-tools` rebuilt (11 minutes in a 6 GB slot); `demos/go/test/go-browser.mjs` has the
probe as a case, a goroutine reading an empty pipe and then the terminal while `main` ticks:
it failed on the old images (the pipe case, status 1) and passes, with the rest of the test,
in Chromium (56.7 s) and Firefox (62.2 s). esbuild's JavaScript API (DevTools' package) builds
a module under Janis with Dolly's `esbuild` as its binary at once, where it hung before.

## Closed (1 December 2026)

Released in v0.1.9 (tag on `99f462dbf`, round 019z2, https://github.com/daugasauron/dolly/releases/tag/v0.1.9): in the release's fixes.
