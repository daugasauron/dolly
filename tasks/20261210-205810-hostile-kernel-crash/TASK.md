# Round 11c: hostile-kernel-browser crashed Chromium's page (Target crashed)

- STATUS: OPEN
- PRIORITY: 200
- TAGS: bug,tests,boundary,0.1.11

## State (11 December 2026, 07:25 JST)

Not reproduced. Every surface was attacked in all 20 runs, 10 in Chromium and 10 in Firefox, alone
on round 11c's images, with no crash; the browsers' renderers peaked at 367 MB. The whole test
then passed in each of the first 6 runs per browser of a second batch (Chromium 224 to 225 s,
Firefox 228 to 230 s, as in 11b); that batch's last 4 runs per browser were still running. With
no crash there is nothing to fix, so no fix was made.

## Seen

Round 11c (unit `dolly-round-11c`, tree `work/night-1201`, round commit 6ce63bde5 over main
f3c447dcd), suites stage, beside three other browser tests (npm, image, amy):
`test/hostile-kernel-browser.mjs` in Chromium failed with "page.evaluate: Target crashed" after
128 s, in `attack()` (line 81, the attack's own evaluate) called from the loop over the surfaces
(line 152). The renderer died during one surface's attack. The failure does not say which surface,
and the outcomes are printed only at the end (`work/night-1201/build/round/suites.log`, about line 3150).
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
generated `default/` routes. Runner: `work/lanea-hostile/build/evidence/hostile/run-hostile.sh`, a `systemd-run --user` unit
per browser, DISPLAY unset, `DEBUG=pw:browser`, a 1 s RSS sample of the unit's processes, and an
uncommitted line printing each surface with its time.

- `work/lanea-hostile/build/evidence/hostile/before-{chromium,firefox}/`: 10 runs per browser, 05:58 to 07:00. Each
  run attacked all 48 surfaces of the loop (where 11c crashed) with no crash and no other failure.
  Each then timed out at the rebuild route, because the tree had only the default snapshot and the
  build needs the snapshots its INSTALL lines name. Peak RSS: a Chromium renderer 367 MB (588 MB
  across all renderers), its GPU process 271 MB, a Firefox content process 327 MB.
- `work/lanea-hostile/build/evidence/hostile/full-{chromium,firefox}/`: from 07:00, 10 runs per browser of the whole
  test, now that the default recipe's snapshots and packs are linked. Runs 1 to 6 passed in both
  browsers. Each of the 48 surfaces had the same outcome as in 11b; the two all-at-once attacks end
  with a different failure from run to run. See `summary.log` for runs 7 to 10.
- In my runs the loop's surfaces begin at: nena's mailbox 81 s, exports:terminal 94 s,
  exports:process 122 s, imports 153 s, records 156 to 190 s. 11b's whole run (225 s) suggests the same pace; 11c ran
  slower beside the other tests, so its crash at 128 s fell in the exports attacks or at the end of
  the mailbox attacks: an estimate, not a measurement.
- Headless Chrome's WebGPU adapter on this machine is the NVIDIA RTX 5070 (Vulkan), not
  SwiftShader. records:gpu therefore runs on the real device and shares it with whatever else uses it.

## Done when

The crash is reproduced and its cause shown, or it recurs nowhere in the rounds of 0.1.11.
