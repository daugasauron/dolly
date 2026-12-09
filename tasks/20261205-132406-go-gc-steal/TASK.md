# Go's garbage collector throws 'steal with local work available' now and then while compiling cmd/compile

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: bug,go

Seen once, in round 7 (5 December 2026, 21:4x). The go image's build stopped while `go install`
compiled `cmd/compile/internal/ssa`:

    fatal error: steal with local work available
    runtime.(*spanQueue).refill / (*spanQueue).steal(0x1343278, 0x1343278)
    runtime.(*gcWork).tryGetSpan / gcDrainN / gcAssistAlloc1 ... mallocgc

The span queue steals from itself (one P: Dolly's Go is single-threaded, task go-threads) and
finds local work, which Go 1.27's collector asserts never happens. Evidence:
`work/night-1201/build/round-seed7-run1-images-1.log` (lines around 17689).

It is rare. The same build passed in rounds 5 and 6, and passed again on the immediate retry
(272.6 s, 21:56): one failure in four builds. Round 7 changes nothing in Go's recipes or toolchain,
and Go uses no threads, so the round's thread Worker reuse cannot reach it.

A failure stops a round's images pass, and the build of the Go seed's chain with it, so it costs a
restart.

Done when the cause is known: Go upstream's wasm path in the collector (then a minimal patch or
`GOEXPERIMENT` choice for Dolly's port, and its effect measured), or something in Dolly. Done
also when the go image builds ten times in a row without it.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 5 December. Go is not a focus.
