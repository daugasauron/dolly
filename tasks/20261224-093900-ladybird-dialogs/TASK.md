# Ladybird: one page's question was answered for another, and two more faults of its dialogs

- STATUS: OPEN
- PRIORITY: 90
- TAGS: ladybird, security, 0.1.12

![The second tab's question, asked after the first was answered](asked.png)

## State, 24 December 2026

The mend and its test are on `fix/ladybird-dialogs`, one commit on 0.1.11 (edf841846) for the browser and one for the test. On 24 December at 03:36 both
questions passed in Chromium; the last step then failed, because the page asked before its first paint. The test now waits for the page and has not
run again since. Firefox: not run.

## The three faults, all in 0.1.11's `ladybird-whitney` (`demos/ladybird/ui/BrowserWindow.cpp`)

1. **A question of one tab replaced that of another.** The window kept one dialog for all its tabs (`m_dialog_view`, `m_dialog_text`,
   `m_prompt`). *Input*: two tabs open, both of whose pages call `alert`, `confirm` or `prompt`; the second while the first's is unanswered.
   *Reach*: the second page's words replace the first's under the person's hand, so a click or an Enter meant for one is given to the other: a hostile page
   that waits in a second tab takes the "OK" a person was about to give. The first page then waits for ever: its script never goes on.
   It needs nothing but the page being open. It stays inside Ladybird: no file, no request the page could not make itself.
2. **A prompt lost the first key pressed in it.** ImGui's field takes no key in the frame that activates it. *Input*: a person who types at once.
   *Reach*: a wrong answer (`ime` for `lime`), or an Enter that does nothing.
3. **A page could end the browser with all its tabs.** `prompt("", TEXT)` whose TEXT is longer than the field (1023 bytes) and is cut inside a
   letter of several bytes: the answer was turned into a `String` by `MUST(String::from_utf8)`, which ends the process.

*Versions*: every one with `demos/ladybird/ui` (from 6591483d7, 17 December): 0.1.11. The Qt frontend before it was not looked at.

## The mend

`m_questions`, a list: each page's question with its own answer field, shown one at a time in the order they came, its tab brought to the front with
it; a closed tab takes its own away. Keys typed while the prompt's field is being activated are held for it, as the address field's are; those typed for another field
before are dropped, not given to the page. The cut text is decoded with a replacement character.

Not mended here, and wanted: the dialog does not say which site asks. `swarm/web-ladybird-next-safe` does, and keeps a question in its own tab instead of
bringing the tab to the front. It mends the same three; merge one of the two.

## A page that asks before its first paint

A real page can do this too. The person sees the question: it stands over a blank page (seen in Chromium at a load of 70). The page
paints nothing until it is answered, so nothing behind the question tells what page is asking.

## Test

    npm run image -- ladybird-whitney
    node demos/ladybird/test/ladybird-dialogs-browser.mjs

Two tabs ask for a colour, the second while the first's question stands; each page must take the colour typed for it, first letter and all; then the cut text.

## To finish

The round that carries `ladybird-whitney`. Nothing in the core changes.
