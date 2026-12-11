# Input: a typed key arrived twice under load (local-llm run 9: /local reached Pi as /llocal)

- STATUS: OPEN
- PRIORITY: 420
- TAGS: bug,input,regression,0.1.11

## Failure

Run 9 of the local-llm series alone on :148 (work/evidence-2026-12-11/local-llm-ten/run-9.log,
22:48 on 11 December 2026, round 11f's images with main's 830c39a14): in Chromium the test typed
`/local` (`page.keyboard.type(value, {delay: 10})` into `#keyboard`, then Enter) and Pi's editor got
`/llocal`, which went to the model as a prompt; the test then waited for /local's list in vain.
The machine was loaded: lane A's GPU stage run on :151 and :149, lane B's X text series on :154 and
:150, and the home planner's test loop. 9 of 10 runs passed.

The page sends a repeat only where the browser marks the event `repeat` (host/input/input.mjs), and
Playwright's type holds no key. Suspect: the keydown path and the textarea's `input` path
(`typeChanges`, since the input-composition fix 2d06737bd on 11 December) both sending one character
when their events are late.

## Next

Lane B (it wrote the input-composition fix): reproduce under load in a headless browser on a
terminal image (no GPU needed), find the race, fix it, and run the input tests ten times alone per
browser, under load as well.
