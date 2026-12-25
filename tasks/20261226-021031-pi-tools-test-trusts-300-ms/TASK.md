# The test of Pi's Slop tool trusts 300 ms

- STATUS: OPEN
- PRIORITY: 150
- TAGS: test,pi,unlock

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

`demos/pi/test/pi-tools.test.mjs` cancels `printf partial; exec sleep 5` with `AbortSignal.timeout(300)` and
expects `partial` in the answer. On a busy PC the shell has printed nothing by then, and the test is red. Seen on
26 December (load about 80) in one whole run of the source tests; green alone. The calls with `timeout: 0.3`, here
and in "A program left in the background holds neither the call nor its timeout", trust the same 300 ms, and the
latter also trusts that both calls end within 3 seconds.

### Mend

- Cancel when the output is there: the tool's update callback (now `undefined` in `run`) shows `partial`, then abort.
- For the timeout itself, which has no such moment: let the command prove it has printed before the time counts, or
  accept the answer with and without `partial` and keep the exact words of the ending.
- The 3 seconds: compare with the 5 of the `sleep` by order (the call ended, the `sleep` still runs), not by clock.

### Done when

The file is green ten times alone and ten times beside a load of 80.
