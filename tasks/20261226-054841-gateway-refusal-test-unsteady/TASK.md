# The company gateway's test of a body without a length failed once

- STATUS: CLOSED
- PRIORITY: 130
- TAGS: tests,guide,parked

## State

26 December: the cause is found and the version already has its mend (7c31fcf80, in `round/unlock`); the red came from an older copy of
the guide. What is left is the second fault below, for the next version: 116a8c5bd on `swarm/gateway-refusal`. Closed once that commit
is merged and the test is green there.

## The finding

**Seen:** 26 December, on `next/tina-page` beside seven other test files on a full PC: "a body whose length is not said is refused, and
none is taken for the next request" (`test/company-guide.test.mjs`) was red once, then green 4 of 4 alone. The message was not kept.

**Not known:** the cause. One to check first: the gateway answers 400 to a chunked body and closes while bytes it has not read are still
in the socket. The system then sends a reset, and the client can lose the answer that was already written. If so it is a fault of the
gateway in the guide, not only of the test: a program would see a broken connection in place of the reason.

**Done when:** the cause is shown by a run that makes it happen on purpose, the mend is where the cause is, and the test is green
100 times running beside a full PC's load.

## Found, 26 December (07)

**The red's cause: the tree it was seen in has an old guide.** `tree-17l` is a copy without git whose `docs/company.md` is of
25 December 06:02, byte for byte the parent of 7c31fcf80 (06:04), the commit that mends this. The old gateway closed after a refusal
without saying `Connection: close`; a client that keeps its connection then sent its next request into the closing one: "socket hang up".

| gateway | crowded processor | closing 0.1 s late, on purpose |
|---|---|---|
| old (tree-17l) | red in 84 of 936 rounds | 30 of 30 |
| `round/last-page` 3ac085ad2 | 0 of 852 | 0 of 30 |

`round/last-page` and `next/tina-page` have the mend; main does not.

**The suspicion above is a second fault, a real one, but not the test's:** its "{}" goes out in one write with the headers (1000 of
1000), so nothing is left unread. A client that still sends when the refusal is given does lose the answer, in this version too:
65 MB sent, 16 of 20; 1 MB in chunks as a stream, 23 of 200; a body written after the refusal, 200 of 200. The refusals with 1 MB
get their answer because their length is said and the gateway reads the body first. Mend: 116a8c5bd on `swarm/gateway-refusal`; after
it all of these get their answer. It changes `docs/company.md`, so it waits for the next version.

**100 runs of the whole test file, four at once, PC at a load of about 50:** 3ac085ad2 100 green, 116a8c5bd 100 green, all 13 tests run
each time. Beside the same seven files: 2 of 2 green on 3ac085ad2 (47 tests each). Scripts: `scratch-07/gw/` (steps.mjs the rounds, slowclose.sh the
late closing, probe.mjs the lost answers).

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
