# Round 11c: hostile-kernel-browser crashed Chromium's page (Target crashed)

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: bug,tests,boundary,0.1.11

## Closed, 15 December 2026

Not reproduced: 40 attack loops and 10 of 10 whole runs per browser without a crash, and rounds 11d
to 11n passed the test. It now names the surface and time of a crash (e032495ce), so a recurrence
opens a new task with that.

## State (11 December 2026, 07:41 JST)

Not reproduced, and unexplained: one crash in 11c. On round 11c's images, run alone, every
surface was attacked without a crash in all 40 runs (20 per browser). The whole test passed 10 of
10 per browser. With no crash there was nothing to fix. The test now names the surface and the time
when a page crashes or closes during an attack, and prints each surface as it begins
(195df08a2; probes `crash-probe*.log`, one passing run per browser `after-*.log`). The next round's run decides whether the crash is ours.

## Seen

Round 11c (unit `dolly-round-11c`, tree `work/night-1201`, round commit 6ce63bde5 over main
f3c447dcd), suites stage, beside three other browser tests (npm, image, amy):
`test/hostile-kernel-browser.mjs` in Chromium failed with "page.evaluate: Target crashed" after
128 s, in `attack()` (line 81, the attack's own evaluate) called from the loop over the surfaces
(line 152). The renderer died during one surface's attack. The failure does not say which surface,
and the outcomes are printed only at the end (`work/night-1201/build/round/suites.log`, about line 3150).
It died after the attack's 2 s of keys, while the test waited for the attack to end. A crash
during the keys rejects that evaluate before anything awaits it. Node then exits on an unhandled
rejection, not through `browserTest`; a probe with CDP's `Page.crash` shows both paths
(`crash-probe.log`, `crash-probe-held.log` below). The test waits up to 12 s there only for surfaces
whose attack holds the Worker, which near 128 s are nena's mailbox, exports:terminal and
exports:process: a likely place, not a proven one.
Round 11b passed the same test in both browsers (224 s and 236 s, `suites-11b.log` line 3189).

## Suspects

- The removal of the HTTP request quota and packages@0's snapshot quota (81d6853b6). It cannot
  matter to this test. The quotas were 256 policy decisions a session and 1,024 snapshots a page
  load. The test makes about 23 HTTP requests a session (11b: `records:http: 19 taken, 4 refused`)
  and 20 packages requests. The 6 s "all at once" attack makes about 60 of each. Neither quota was
  ever reached, so removing it changes no request this test makes. Concurrency was bounded before
  and still is: one HTTP transfer per mailbox slot (`NetworkTransport.slots`) and one packages
  request at a time (`PackagesTransport.active`).
- The other changes since 11b: `host/input/input.mjs` (a key without a code counts as a key when
  the textarea lacks focus) and `compose()` in `test/browser.mjs`. The test's keys (`x`, Enter) have
  codes, so neither path changes for it.
- Chrome was not updated (156.0.8078.47, installed 20 October). The kernel log shows no OOM kill
  during the round. The renderer died on its own (a V8 heap limit or a CHECK); its reason is lost
  because Playwright deletes the profile's crash dump.
- 11c's machine was busier than 11b's (npm-browser 1038 s against 721 s).

## Reproduction (lane A, 11 December)

Tree `work/lanea-hostile` (fix/hostile-kernel at main 72d827976, same page, host and test code as
the round commit) with 11c's dist (`dolly.wasm` identical), the default image, and the round's
generated `default/` routes. Evidence in `work/evidence-2026-12-11/hostile-kernel/`. Runner:
`run-hostile.sh`, a `systemd-run --user` unit per browser, DISPLAY unset, `DEBUG=pw:browser`, a 1 s
RSS sample of the unit's processes, and a line printing each surface with its time.

- `before-{chromium,firefox}/`: 10 runs per browser, 05:58 to 07:00. Each
  run attacked all 48 surfaces of the loop (where 11c crashed) with no crash and no other failure.
  Each then timed out at the rebuild route, because the tree had only the default snapshot and the
  build needs the snapshots its INSTALL lines name. Peak RSS: a Chromium renderer 367 MB (588 MB
  across all renderers), its GPU process 271 MB, a Firefox content process 327 MB.
- `full-{chromium,firefox}/`: 07:00 to 07:39, 10 runs per browser of the whole test, now that the
  default recipe's snapshots and packs are linked. All passed: 10 of 10 in Chromium (224 to 226 s)
  and 10 of 10 in Firefox (228 to 230 s), 11b's times. Each of the 48 surfaces had the same outcome
  as in 11b in every run. The two all-at-once attacks end with a different failure from run to run.
- In these runs the loop's surfaces begin at: nena's mailbox 81 s, exports:terminal 94 s,
  exports:process 122 s, imports 153 s, records 156 to 190 s. 11b's whole run (225 s) suggests the
  same pace. 11c ran slower beside the other tests, so its crash at 128 s fell in the exports attacks
  or at the end of the mailbox attacks: an estimate, not a measurement.
- Headless Chrome's WebGPU adapter on this machine is the NVIDIA RTX 5070 (Vulkan), not
  SwiftShader. records:gpu therefore runs on the real device and shares it with whatever else uses it.

## Done when

The next round's run names the surface if the crash recurs: then find its cause from that surface.
If the crash does not recur in the rounds of 0.1.11, close the task as not ours.
