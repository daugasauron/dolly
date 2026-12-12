# Input: a typed key arrived twice under load (local-llm run 9: /local reached Pi as /llocal)

- STATUS: OPEN
- PRIORITY: 420
- TAGS: bug,input,regression,0.1.11

## State (12 December 2026, 13:54)

Not reproduced, cause not found. Ready to merge: fix/doubled-key (a339193f4, 0e677839b, 0d303899b)
makes local-llm's `type()` send Enter only once Pi's editor shows the text typed (whitespace removed,
as the editor wraps), between the screen's last two rules, and fail naming what the editor holds, so
a recurrence says whether the key doubled before Enter.

Ten runs of local-llm-browser on round 11g's images with the change, both browsers each
(work/evidence-2026-12-12/local-llm-doubled-key/again-run-N.log, again-summary.txt): 10 of 10, runs
1 to 4 on :148, 5 to 10 on :154 (12:46 to 13:54 beside round 11i's images stage, load average about
25). Run 4's summary line is missing: its runner was paused for a quiet window and ended; its log
has both browsers' passes.

The first ten (again on :148, 06:35) failed 7 of 7 at the first `/local`: the check read the
screen's first two rules, which after the first task are a bash tool call's box. My experiments had
run Pi without tools, so the check never ran past a first prompt before its commit; the fix reads the
last two rules, checked on the fourteen failing screens first.

## Hunt (lane B, 11 and 12 December)

Headless, Chrome and Firefox, typed as local-llm types (`#keyboard` focused, `keyboard.type` with a
10 ms delay), on round 11f's images (work/evidence-2026-12-11/doubled-key/, the experiments in
work/evidence-2026-12-11/doubled-key/exp/):
- Pi's editor on pi-local, "/local" then Enter, the editor checked to hold exactly "/local" before
  Enter, the list's title ("Local models ·") after it, Escape and an empty editor: 1,200 rounds
  under round 11g's load (load average 24 to 42, hunt2.txt), 250 quiet. All as typed.
- The bytes: "/local" and Enter typed into a janis reader with Pi's kitty flags (7), every byte
  compared (plain text for presses, CSI codepoint;1:3u for releases): 2,400 rounds under load and
  400 quiet (hunt.txt). All as typed: page, input ring, Ghostty's encoder, pty and janis's readRaw
  delivered each key once.
- Quiet: 160 lines into cat on default, 105 rounds of Pi's editor on pi-minimal.
- Three early "failures" were the experiment's: "Local models" is also in the slash command's
  suggestion ("local … Local models: install, switch…"), so under load Escape went before Pi had
  read Enter; the list opened after it, and the next round's "/local" and Enter chose its first row
  (lfm3: "Install LFM3-1.7B?", or Firefox's "lfm3 · cannot run"). The checks above removed them.

Read, not the cause: the page's keydown sends a key and prevents its default in one synchronous
handler, so the textarea gets no input for that key (unchanged by 2d06737bd, which changed keys
without a code and compositions); the kernel's input ring, the pty's TERMINAL_READ, the supervisor's
deferred retries and janis's readRaw have no path that delivers a byte twice; pi-tui drops kitty's
release sequences before its components. Not tried: run 9's conditions, Chrome headful on X11 with
the model loaded on the GPU.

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
