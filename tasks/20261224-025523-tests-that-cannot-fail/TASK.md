# The hostile-kernel test's microphone requests never reach the page, and six more checks pass with the tested thing gone

- STATUS: CLOSED
- PRIORITY: 210
- TAGS: audit,test,boundary,security

## State
Found by reading and running, 24 December 2026, at main c43b4bd9c. Nothing is changed. Twenty-two tests of the kernel, page, sessions and network policy were read: hostile-kernel, perimeter, boundary, network, csp, html, process, process-memory, threads, host-modules, nena, core, session-save, -unsaved, -large-file, -offline, ending; and the node tests http-policy, http-broker (its first quarter), session-file, session-recovery, session-transport. They are good tests as a whole: most say what was reached before they say what was not. No wait that swallows its time-out was found among them, and no comparison with itself.

None of this is a hole in the boundary. It is places where a hole would not be noticed.

## The finding
**1. The microphone's hostile requests are all refused at the door (proven, by running and in the round).**
`test/fixtures/hostile-kernel.mjs:187` sends OPEN with scope 0. `host/runtime/lease-bridge.mjs` (`!scope`) refuses that with EINVAL, and everything after it, since nothing is open. The fixture's own code sent 2,000 times through the real bridge: **0 reach the page** (`scratch-A5/microphone.mjs`). The round's `suites.log` of 23 December says it too, for both browsers: `records:microphone: ready, 0 taken`. It has been so since the records came (aa03ecf46, 3 December). So what the page does with a hostile kernel's OPEN, READ and forged frame counts has not been tested by this test.

**2. The test prints that number and does not judge it.** `test/hostile-kernel-browser.mjs:253-256` asks `taken > 0` for nena and, in Chrome, the GPU; http and packages have their refusals counted. For **html, download, microphone, clipboard, upload and session** nothing is asked, and for the console only that at most 16 MiB are held, which 0 also is. The file's head says "a surface it never reached fails the test". In that round the others were reached (9 to 20 taken; 4 MiB held).

**3. Four "nothing was found" checks with no proof that the finder works:**

| Check | Passes when |
| --- | --- |
| `test/boundary-browser.mjs:87`, no view of kernel memory in the page's heap | Chrome renames one string of its heap snapshot. The function run on Node's snapshot finds a 64 MiB buffer, and finds nothing once `backing_store` is spelled otherwise (`scratch-A5/heap.mjs`). A browser update can do that silently |
| `test/perimeter.mjs:146-152`, no hostile value reached a place that runs code or loads a URL | the recorder recorded nothing: `checkLedger` given empty lists passes (`scratch-A5/ledger.mjs`). Used by perimeter and hostile-kernel, the two main tests of the boundary |
| `test/csp-browser.mjs:37`, no violation of the strict policy | the server no longer sends the policy, or the browsers word the message differently (read) |
| `test/process-memory-browser.mjs:21-38`, dead processes keep no memory | the browser is no child of the test, so that every sample is 0 (read) |

**4. A size limit that is not there.** `test/session-recovery.test.mjs`, last lines: a save of 512 MiB + 1 is refused. The limit is 16 GiB (`kernel/session-records.h:21`), and `session-large-file-browser.mjs` recovers more than 2 GiB. The file is refused because it still holds the invalid save of the step before. With both size checks taken out the test passes (run).

**5. Refusals nobody asks for.** Each guard of three files was switched off in turn and the unit tests run (`scratch-A5/mutate.py`): 11 of 20 in `page/http-policy.mjs`, 21 of 37 in `host/http/broker.mjs`, 9 of 15 in `host/snapshot/transport.mjs` can go unseen by them. Those read have mostly a second barrier behind them, or refuse a rule that would match nothing. Three do not:
- `http-policy.mjs:228`: an empty list of inherited policies is refused. Without it, a page opened from a restricted one with an empty list has no restriction.
- `transport.mjs:119` and `:84`: a save that ends early, or skips a piece, is refused. Without them it is stored as whole.

No browser test names their messages; whether one would fail was not run.

## Ways to reconcile
Recommended, all in `test/`, nothing is rebuilt:
1. `hostile-kernel.mjs`: OPEN with scope `1n`, and `++microphoneSequence` in place of `(microphoneSequence = 1)`. With both, requests reach the page in the same trial; with the scope alone, 2 of 2,000. What the page then does is new ground: run it in both browsers before it goes in.
2. `hostile-kernel-browser.mjs`: `taken > 0` for every `records:` surface that did not end its session, but the GPU's without an adapter; for the console `held > 0`.
3. A proof of the finder in each of the four: boundary holds a 64 MiB buffer on the page once and expects it found; `checkLedger` expects a `Worker` among the values, since every boot makes one from the page's own files; csp ends with a script the policy forbids and expects one violation; process-memory expects a baseline above 0. The first two are guesses until run in both browsers.
4. session-recovery: the last three lines out.
5. The two tests below, at the end of their files. Tried: each fails with its guard taken out.

At the end of `test/session-transport.test.mjs`:
```js
test("a save that ends before its declared size, or skips a chunk, is refused", async () => {
  for (const [field, value, reason] of [[Mailbox.totalSizeLow, 100, /incomplete/], [Mailbox.chunkSequence, 2, /skipped/]]) {
    const f = fixture();
    f.transport.wake = () => { f.publish(); Atomics.store(f.words, field, value); f.complete(); };
    await assert.rejects(f.transport.capture({ timeoutMilliseconds: 500 }), reason);
  }
});
```
At the end of `test/http-policy.test.mjs`:
```js
test("an inherited policy that says nothing is refused, not taken for no restriction", () => {
  for (const inherited of [undefined, null, [], {}, Array(17).fill({ rules: [] })]) {
    assert.throws(() => restrictDollyHttpPolicy(new DollyHttpPolicy(), inherited), /Invalid inherited/);
  }
});
```

## Done when
The round's log has no `records:` line with 0 taken but the GPU's in Firefox, and a page whose recorder is taken out fails perimeter.

Closed, 27 December 2026. In the release: the microphone is opened as the module asks (c6b14ab4a) and the test fails where a module took nothing; the six checks judge what was recorded. Passed in Chrome and Firefox. Proof by taking each check out was not repeated.
