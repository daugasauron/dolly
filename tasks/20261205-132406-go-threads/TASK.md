# Go programs run on one thread: goroutines on Dolly's threads@0, measured first

- STATUS: CLOSED
- PRIORITY: 140
- TAGS: go,threads,performance

Found 5 December 2026. The owner, on hearing that Go in Dolly is single-threaded: "why is go single
threaded?.. Does that even make sense?". After 0.1.10.

## What is so

Dolly's Go (`GOARCH=wasm64`, demos/go) builds on upstream Go's wasm runtime, which has never had
threads. `newosproc` is `throw("newosproc: not implemented")`
(`build/go-port/host/go/src/runtime/os_wasm.go:113`), and the runtime's locks are the
single-threaded `lock_js.go`. Every goroutine runs on one M. `demos/go/README.md` ("Limits") says:
"A program is one thread and `runtime.NumCPU` is 1". The go package sets `GOFLAGS=-p=4`, so a build
gets parallelism from separate compile processes, each in a Worker of its own. Go's recipes
declare no `threads@0`.

Dolly has threads that C, C++ and Rust use (threads@0: a Worker each, shared memory, futexes), so
for Dolly this is a limit inherited from upstream, not a choice.

## What it costs (to measure first)

- One core for any Go program: goroutines are concurrent but never parallel.
- A goroutine blocked in a system call (a read on a socket or pipe) may stop every goroutine. To
  check in Dolly's port; it would matter for network programs (rclone) and servers.
- Go's garbage collector on one thread takes paths a threaded one rarely takes: see task go-gc-steal.

## What a port would take (to design, with Fable)

- The runtime: `newosproc` on threads@0, futex locks (lock_futex.go) in place of lock_js.go, a
  per-thread `g` (the wasm backend keeps it in a global, which each Worker's instance has its
  own of), and thread exit.
- The compiler: the wasm backend compiles `sync/atomic` and the runtime's atomics as plain loads and
  stores; threads need the threads proposal's atomic instructions and fences.
- Stopping the world and preemption: cooperative, at the stack-check prologues, since there are
  no signals to preempt with.
- A seed input: the Go seed changes, so it takes two rounds.
- How far this departs from upstream, and what of it could go upstream.

## Done when

1. A Fable design measures what one thread costs real Go programs in the catalog (rclone, the Go
   tools, a Go server under load) and lays out the port with an estimate.
2. The owner decides.
3. If it goes ahead, a threaded Go passes the go demo's tests and a parallel benchmark uses more
   than one core in Chrome and Firefox.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 5 December. Go is not a focus.
