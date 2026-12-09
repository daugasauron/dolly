# Module review: html@0, show the user an HTML page or form; the user answers or closes it

- STATUS: CLOSED
- PRIORITY: 170
- TAGS: modules,host-modules

The owner (2026-12-01), on the audit's question about trusted code: "I want you to investigate and improve each module separately. Some modules should be more stable than others, if there's some weird one it doesn't matter much, GPU is mostly for show at this point, but runtime and display are very important."

Stability wanted: medium.

## What it owns ([`host/html/module.json`](../../host/html/module.json))

Imports: `env.dolly_html_dispatch`.

- `host` (276 lines): [`host/html/html.mjs`](../../host/html/html.mjs)
- `kernel` (53 lines): [`host/html/kernel.c`](../../host/html/kernel.c)
- `client` (16 lines): [`host/html/client.c`](../../host/html/client.c)
- `contracts` (36 lines): [`host/html/dolly-html-0.wat`](../../host/html/dolly-html-0.wat)
- `headers` (35 lines): [`host/html/html.h`](../../host/html/html.h), [`host/html/html-abi.h`](../../host/html/html-abi.h)


## The review

What the module gives and to whom; whether each file it names is its own; its open tasks
(`tatr ref`, `grep -rl html@ tasks/`); its tests and what they leave out; defects found.
Fixes that stay inside the module are made and tested in both browsers; a change to its contract
or to another module is written here for the owner, not made.

## Done when

A dated State here says what was reviewed, what was fixed (commits, tests) and what is left.

## State, 1 December 2026 (night review)

Read `host/html/html.mjs`'s popup: a srcdoc frame sandboxed `allow-same-origin allow-forms` (no scripts, popups, modals or navigation), the guest's document parsed by DOMParser and copied element by element from an allowlist of tags and attributes into new elements (no URL, style, script or event attribute survives; password, file and image inputs left out), autofill off on every form and control, the submit event taken by the page. The parser's own depth limit bounds the copy's recursion. No defect found. 3 tests.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 1 December. No review was made since the owner's request of 1 December. When reviews resume, runtime@0 and display@0 come first (the owner: "runtime and display are very important").
