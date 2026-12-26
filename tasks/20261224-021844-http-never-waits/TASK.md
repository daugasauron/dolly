# A program cannot wait for a network answer: every HTTP client sleeps and asks again

- STATUS: CLOSED
- PRIORITY: 240
- TAGS: audit,core,http,kernel,performance,unlock,parked

## State
Found by reading, 24 December 2026, at main 069e5a4c0. Not run. Nothing is changed. Still so on round/0.1.12 (edf841846).

## The finding
When a program reads a key, a finger, a frame, a package or an upload, its call waits in the kernel and is woken
(`host/input/kernel.c:203,293`, `host/touch/kernel.c:217,302`, `host/display/kernel.c:501`, `host/packages/kernel.c:115`,
`host/upload/kernel.c:113`, `kernel/device-lease.c:86`). Asking for a piece of an HTTP answer does not: `http_poll` returns 0 when nothing
has come (`host/http/kernel.c:102`) and the call answers "not ready" at once (`:254-280`). The request has a sequence and a reserved
word (`:263`), so a caller cannot even say how long it would wait. The page's half already rings when a piece is there
(`Atomics.notify`, `host/http/broker.mjs:112,124`), but `host/http/http.mjs:45-60` registers no `serviceOnNotify`, as input
(`input.mjs:1025`), display (`display.mjs:468`) and touch (`touch.mjs:209`) do.

So each client wrote its own sleep:

| Client | Sleeps |
| --- | --- |
| the C client, `host/http/client.c`, `dolly_http_perform` (when all 16 slots are busy too, for ever) | 10 ms |
| libcurl, `host/http/libcurl.c:835` and `:1111-1135` | 10 ms |
| Codex, `demos/codex/config/reqwest-broker.rs:51,102` | 2 ms |
| the Rust tokio fixture, `demos/rust/test/fixtures/rust/tokio/src/http.rs:43` | its own |
| Python, `demos/python/cpython-transport.py:47,83` | 10 ms |
| Janis, `demos/javascript/dolly-node.js:742-760` | asks at every turn of its event loop |
| Go's net/http (task 20261023-130547-go-net, 27-31) | 0.1 to 10 ms |
| Ladybird (tasks/20261123-224919-ladybird, line 731) | a poll while a transfer runs |

libcurl also refuses `curl_multi_wait` with other descriptors, because "Transfers have no descriptor to wait on" (`libcurl.c:1123,1131`):
a program that waits for a pipe and the network at once must poll both.

The answer comes in pieces, one at a time: the address, the status line, each header and the blank line are a piece each
(`broker.mjs:316-323`), the body at most 64 KiB a piece (`:331`), and the next is written only when the last was read. A client that finds the
slot empty sleeps its whole time. By that arithmetic (a guess, not measured) a 10 ms client may need about 200 ms for an
answer with 20 headers, and takes at most about 6.4 MB/s of a body if it sleeps once a piece. If the next piece is there before it asks, it
does not sleep, so the real loss is less. Measured before: Janis `fetch` at about 11 MB/s (task 20261001-214000-pi-local-model:141),
cause not looked for there.

It was seen and left: task 20261001-000000-host-modules (153, 273-276) kept the poll "for an unmeasured gain", and task 20261030-084000 (56) says a
wait on the notification would not poll. Since then the ports in the table came. Measure first.

## Ways to reconcile
1. Recommended: the poll request's reserved word becomes a time to wait; with it, the kernel defers the call as input's does, and `http.mjs`
   registers each slot's state word with `serviceOnNotify`. 0 keeps today's behaviour, so no program breaks. The same wait for a START when all
   slots are busy. Then the sleeps go from the C client and libcurl, and from the ports when each is next built. Kernel, client and one line
   of page code: the seed and so every image; with the next batch, beside 20261222-090033-http-admission-blocks-kernel.
2. After it: a descriptor that `poll()` reports readable, as /dev/input is, for event loops (Janis, Go, tokio, curl_multi). More contract, and
   the only one that lets a loop wait for several things at once.
3. All headers in one piece: fewer round trips, but the contract promises one header line a piece and every client changes.
4. Shorter sleeps in the clients: more processor, still a poll.

## Done when
- A time to first byte and a throughput are measured before and after, for the C client and Python, in Chrome and Firefox.
- `host/http/client.c` and `host/http/libcurl.c` have no `usleep`.
- An idle program with one open request makes no calls.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
