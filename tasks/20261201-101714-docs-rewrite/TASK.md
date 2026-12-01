# The documentation from scratch: brief, by component, diagrams and links to code

- STATUS: CLOSED
- PRIORITY: 350
- TAGS: docs

The owner (2026-12-01): "I want to rewrite the documentation completely from scratch, including
the readme. It should be BRIEF, no walls of text. Diagrams and flowcharts, short descriptions, and
links to code. Separate the documentation into logical components."

Scope (said to the owner, not corrected): README.md and docs/; the demos' own READMEs stay;
AGENTS.md stays apart from its links. `docs/browser-boundary.md` keeps its role as the
hand-reviewed review map of browser authority (AGENTS.md). The audit of 2026-12-01 found claims
that contradict the code (`20261201-093700-core-05`): every fact carried over is checked against
the code first.

## Done when

Each component has one short page with a diagram, a few lines and links to its code; the README
is one screen; `dolly-docs` and the site's documentation follow the new files; the documentation
link check passes; nothing in the old docs that is still true and needed is lost.

## Closed (2 December 2026)

`5602c45d4` on `night/2026-12-01`: README 206 -> 126 lines (with the core images' list the menu
reads), docs/ 4,880 -> 1,389 lines in 19 files, 24 Mermaid diagrams, every page with its code
links. Checks: link rules of the packager, test/platform-documents.test.mjs, docs-browser and
npm-browser in both browsers. The owner reviews the result; what reads wrong is a new task.

Not rewritten tonight: `host/README.md` (the manifest reference, 279 lines) and `abi/README.md`,
which the docs package ships beside the pages; the demos' READMEs.

