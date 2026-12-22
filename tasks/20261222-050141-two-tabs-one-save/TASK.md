# Two tabs that save one named session: the first one's work is lost without a word

- STATUS: OPEN
- PRIORITY: 200
- TAGS: snapshot,data-loss,page,0.1.11

Found by Codex (22 December, the packaged ca6ac9516, Chrome): two independent tabs restore the same
named save, each changes something and saves; both report saved, neither asks, and the save holds only
one tab's work. One tab after another does ask. host/snapshot/ui.mjs:121 looks whether the save changed
before the capture; session-store.mjs:196 puts it after, without looking again.

Older than 0.1.11's candidate, so not a regression, but the workspace (20261222-045827) promises that
work survives. Codex trials a check and write in one IndexedDB transaction. The page's code only: no
image rebuilds. Done when: of two tabs the second is asked (overwrite, or save under another name),
in both browsers, a test in test/, and nothing is written before the answer.

22 December: fixed on fix/two-tabs-save (b21435a70, Codex's patch): the test fails on the old page and passes in
Chrome and Firefox here. Closed when the round with it passes; Codex runs it 10 times.

Codex: session-save-browser.mjs 10 of 10 in Chromium and Firefox on b21435a70's bytes.
