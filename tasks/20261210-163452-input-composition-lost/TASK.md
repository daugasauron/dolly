# Input: composed text and characters beyond a US keyboard lost since phone-controls (round 11b: shell-browser, sdl2-browser)

- STATUS: OPEN
- PRIORITY: 400
- TAGS: bug,input,regression,0.1.11

## Seen (round 11b's suites, 11 December)

The suite logs are in work/night-1201/build/round/suites.log.

- `test/shell-browser.mjs` fails in Chromium at line 76. The test dispatches an IME composition
  (`compositionend` on `#keyboard`) that straddles the 88-byte input packet boundary, with a BOM,
  あ and 😀 at its end. The command never reaches the shell: `composed.txt` is never written.
- `demos/sdl2/test/sdl2-browser.mjs` fails at line 70. `./probe input` receives "aB!éxx ✓" where it
  expects "aB!é😀xx日本語 ✓". The emoji and the composed 日本語 are lost for a program holding the
  input lease.
- The suites last passed in round 10o. 11a's suites never ran, so 11b is the first round with
  phone-controls (b2ca6f95b, 97750e13f, merged 1246346e2).

## Likely cause

phone-controls made the textarea the phone keyboard's: each change of it goes to the guest as typed,
and as a US keyboard's keys for a program holding the lease. Before, the page read
`compositionend`. Either a composition no longer types at all, or for a lease holder it can only
become US keys, so anything beyond them is dropped. A desktop IME (Japanese, Chinese) or an emoji
picker would lose its text the same way, so this is a real regression, not a test's.

## Why it was missed

phone-controls' ten-run series covered phone-browser, desktop-phone-browser and touch-browser, but
not the existing tests of the same input path, shell-browser's IME case and sdl2-browser's input
probe. Every test that exercises the changed code runs before a merge.

## Done when

- Composed text and any Unicode (BMP and beyond) reach both the shell and a program holding the lease
  (SDL; X through its text path), in Chrome and Firefox. The phone keyboard's behaviour from
  phone-controls still holds.
- shell-browser, sdl2-browser, phone-browser, desktop-phone-browser and touch-browser each pass 10 of
  10 alone per browser.
- The fix is page-side only, so no round is needed. Check it with `scripts/core-impact.sh`.
