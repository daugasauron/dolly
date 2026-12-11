# Speech: Firefox lost 0.8 s of sound in round 11d (speech-browser)

- STATUS: OPEN
- PRIORITY: 400
- TAGS: bug,speech,microphone,firefox,0.1.11

## Failure

Round 11d (night-1201, round/seed-10 at eb5bd498e), suites stage, 14:14 on 11 December 2026: the
only failure. `demos/speech/test/speech-browser.mjs`, test "speech" in Firefox: the sentence was
transcribed whole, then speech-to-text printed "(0.8 s of sound were lost: the model fell behind)"
and the test's `doesNotMatch(/were lost/)` failed. Chromium passed (19.1 s).

The lost frames are microphone@0's `dropped_frames`: the ring the host fills overflowed before the
program read it.

## Why it may be a regression, not load

Firefox's "speech" passed in all seven earlier rounds, 18.6 to 21.8 s (10h, 10l, 10m, 10n, 10o,
11b, 11c). 11d is the first round with fix/firefox-boot-stall (f5c7e1c7c): the page, not the
runtime Worker, now makes the memory grower and the GPU Worker.

## Next

After 11d's GPU stage: speech-browser alone, 10 runs per browser, in night-1201 on a quiet
machine. If Firefox loses sound, run the same on 11c's commit (before the boot-stall merge) to
confirm the cause, then fix it. If 10 of 10 pass, the failure was load: decide whether the
no-loss check belongs in the round's suites.
