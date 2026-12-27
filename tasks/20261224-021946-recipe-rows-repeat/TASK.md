# A Dollyfile row takes one name and an archive takes three rows, so a third of the catalog's rows repeat

- STATUS: CLOSED
- PRIORITY: 110
- TAGS: audit,dollyfile,recipes,maintainability,parked

## State
Counted over the 387 recipes of main e65e5edec, 24 December 2026, by script. The round branch leaves the language alone.

## The finding
The rows, by kind: `SLOP` 2,060, `REQUIRES TOOL` 2,019, `REQUIRES HOST` 1,474, `FILE` 1,474, `SOURCE` 795, `INSTALL` 668, `EXPORTS TOOL`
495. Three gaps in the language make most of the repetition:

1. **One name a row.** `REQUIRES` and `EXPORTS` take a single name. `Dollyfile-system-build` spells each command of its own four
   times: a `SOURCE`, a four-line `SLOP cc`, an `EXPORTS TOOL`, and the list its manual pages are made from. sbase's 40 tools
   stand twice, in a list and in 42 `EXPORTS TOOL` rows. A name missing from one of them is found by the build or not at all.
2. **No row takes an archive apart.** 241 of 387 recipes have a `SOURCE x.tar /tmp/x.tar`, a `SLOP tar -xf` (283 rows) and
   then, 179 of them, a `SLOP rm` for it.
3. **`REQUIRES TOOL` is the largest class but one, and what it buys is small.** Earlier audits said so twice and nothing came of it:
   20261012-230015-audit-fable, point 8 ("no commit records it catching a mistake", 445 rows then) and 20261201-093700-pkg-05
   (1,736 rows, 18% of all). It has grown each time. A missing tool stops the build at the step that uses it, with
   "command not found (amy which NAME)".

The recipes pin each other by SHA-256, so every edit of one row passes on to all that depend on it. Fewer rows are fewer such edits.

The JavaScript parser is the only one (`site/dollyfile-view.mjs`; the engine executes its rows), so a change to the language is
made once. That part is in good order.

## Ways to reconcile
Recommended, as one new language version, since each touches the parser, the Studio, the documents and the recipes:
- `EXPORTS TOOL a b c` and `REQUIRES TOOL a b c`, `REQUIRES HOST x@0 y@0`: the parser expands them to today's rows, so the engine
  and the receipts do not change. By script over the recipes, about 3,000 rows become under 900.
- Decide on `REQUIRES TOOL` with the figures above: drop it, or keep it for what a package's users must install.
- An archive row, or `SOURCE ... /dir/` for a `.tar`, comes after, if at all: it puts an archive reader in the engine.

The first is the parser and the recipes' text: every recipe's hash changes, so every image, once; it goes with a round that
rebuilds them anyway.

## Done when
`Dollyfile-system-build` names each of its commands no more than twice, and the decision on `REQUIRES TOOL` is in
`docs/dollyfile.md`.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
