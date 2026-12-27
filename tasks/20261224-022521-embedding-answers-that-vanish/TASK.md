# What a page of one's own calls answers wrongly or not at all in five small places

- STATUS: CLOSED
- PRIORITY: 100
- TAGS: audit,npm,docs,frontend,parked

## State
Found by reading, 24 December 2026, at main 069e5a4c0. The first was run in Node with a stand-in for the page
(`work/swarm/audit/scratch-A2/wait-times-out.mjs`); the others are read. Nothing is changed. Still so on round/0.1.12 (edf841846).

## The finding
- **A wait that failed says it succeeded.** `docs/embedding.md` gives `waitForInteractiveTerminal(pattern)`. Called so, it does not reject when
  the pattern never comes: only a second argument, which the document leaves out, makes it throw (`page/terminal-text.mjs:12-13`, `:62`). It
  resolves with a pid after a minute; in the script, 0. All our tests pass the second argument, so none sees this.
- **A wrong image name** gives "invalid Dolly boot options" (`page/browser.mjs:82`), the same words as four other mistakes (`:192`).
- **`files` with `session` are not written** (`:89`). That is meant, and the code's comment says it; the document says "written before the program
  starts". `init`'s page passes both, so a skill changed on the site does not reach a saved session.
- **`dolly-build init` and `add` take `--browser` and `--no-browser-sandbox`** and do nothing with them (`scripts/dolly-build.mjs:62`, `:88`); with
  `--browser firefox` the second does nothing either (`:68-72`).
- **"install an image package, which holds the terminal"** (`:376`): the terminal's own package holds it too, and is what `init`
  and `add` install.

Checked and right: every other option and handle member in `docs/embedding.md` exists and acts; `submit()` rejects when the image has ended.

## Ways to reconcile
1. **Recommended:** mend the five where they are: a default for the description, the image's name in the error, one sentence in the document, a
   usage error for the options, the display package's name in the message. Page and scripts only; rebuilds no image.
2. Take `waitForInteractiveTerminal` out of the document and keep it for our tests. It loses the one way a page has to know its program is up.

## Done when
- `waitForInteractiveTerminal(/never/)` rejects.
- A wrong `image` is named in the error.
- `dolly-build init x --browser firefox` prints the usage.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
