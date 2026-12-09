# Dollyfile: HTTP has no catalog user, and role and export checks are written in C and in JS

- STATUS: CLOSED
- PRIORITY: 110
- TAGS: audit,dollyfile

From the audit of 2026-12-01 (`work/audit-1201/REPORT.md`, Dollyfile engine). The engine and the
language are the stable part of the core: 15 instruction words at v0.1.0, 16 from v0.1.3 (`USE`),
17 from v0.1.8 (`HTTP`), sub-forms removed in v0.1.5; `programs/dollyfile.c` 2,183 lines at
v0.1.0 and 2,211 now; one text parser (`site/dollyfile-view.mjs`) shared by the page, the
scripts, the lint and Studio; `docs/dollyfile.md` matches the implementation instruction for
instruction (`work/audit-1201-evidence/packages/directives.tsv`). Two small things remain.

## HTTP is used by no recipe of the catalog

`HTTP` (DOLLY 8, v0.1.8) gives an image its network rules. `grep -rn '^HTTP ' Dollyfile*
demos/*/Dollyfile*` finds none in 307 recipes; the catalog's own agent images (`pi-agent`,
`codex-agent`) declare no network rows and run under the page's default policy, which admits any
HTTPS origin (`page/http-policy.mjs:188-197`). The instruction is exercised by tests and by
`dolly-build` projects only. AGENTS.md: the core is battle tested by the demos that use it.
Question: should the agent images state their rules with `HTTP`, so the instruction has a real
user and the published agents run hardened? What settles it: the owner's answer; then the rows
for Pi's and Codex's providers and their browser tests.

## Checks in two languages

Roles, the file name matching the image, `INSTALL`'s host requirements, export scope and `ENTRY`
are checked in C by the engine (`programs/dollyfile.c:213-350`, `:1013`, `:1322`, `:1659`,
`entry_retained`) and again in JS (`site/dollyfile-graph.mjs:30-67`,
`scripts/lint-dollyfiles.mjs:14-37`). The closed task `recipe-parsers` (2026-10-14) records why
the page has its own parser: it must refuse a recipe before a build starts. The engine regrew 88
lines after the one-parser cut. Question: is the JS side a lint that may lag the engine, or a
second implementation that must agree, and if the second, what test holds them together (one
corpus of refused recipes run through both)?

## Data, no question

`REQUIRES TOOL` rows are 1,736 of 9,515 directive rows (18%; 681 at the October audit), 77% of
them naming base tools. The owner ruled on 2026-10-14 that the assertions are the explicit
contract; the figure is recorded so the next audit can compare.

## State, 1 December 2026

The integrator's to do: `HTTP` rules for `pi-agent` and `codex-agent` (their providers), so the published agents run under a stated policy and the instruction has a user; browser tests for both. Belongs with arch-03's network work. Not started.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 1 December. An audit finding not taken up.
