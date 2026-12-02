# Tests that assert wording or source spelling: 85 at v0.1.5, 102 at v0.1.9

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: audit,tests

From the audit of 2026-12-01 (`work/audit-1201/REPORT.md`, bloat: the test harness). Recurs from
the core audit of 2026-11-07 (finding 3.6, "about 75 prose assertions").

## What it is

AGENTS.md: "Do not test implementation spelling, user-facing prose or the wording of other
tests."

- Regex assertions whose pattern is a message of two or more words: 85 in v0.1.5's tests, 102
  now, counted by the same script on both trees
  (`work/audit-1201-evidence/core/q6-prose-assertions.tsv`). Most: `test/cloudflare-pages.test.mjs`
  18, `test/dollyfile-graph` 10, `test/site-release` 7.
- Tests that read a source file and match its text: `test/amy-browser.mjs:316-318` requires the
  text `maxSnapshots = 1024`; `test/host-modules.test.mjs:148-160` matches struct initializers
  in `kernel.c` files; `test/dolly.artifacts.mjs:225-226` matches `page/kernel-plugin.mjs`;
  `test/preparation-cache.test.mjs:21-26` cuts a shell script at `"\nif [["`;
  `test/npm-browser.mjs:180-200` runs the docs' code blocks and asserts their text
  (`q6-source-reads.txt`).
- A `const run =` helper is defined in 21 core browser suites.

The harness itself is in proportion: `test/` is 25.7k lines against 66.9k of core, a ratio of
0.38 (0.34 at v0.1.5); `node --test 'test/*.test.mjs'` passes 402 of 402 in 21.9 s
(`q6-source-suite.tap`); the exact import and browser-API allowlist tests AGENTS.md asks for
exist (`test/browser-apis.test.mjs:96`, `test/dolly.artifacts.mjs:158,420,444`,
`test/host-modules.test.mjs:106`, `test/boundary-browser.mjs:60`).

## Why it is so

JavaScript errors carry no code, so a test that must tell one refusal from another matches the
message. Some of the 102 are that and are tests of behaviour; some are prose. The audit counted,
it did not sort them.

## The question

Do refusals get codes (then the message is free to change), or are message matches accepted as
the discriminator and the rule in AGENTS.md narrowed to prose that discriminates nothing?

## What would settle it

Sort the 102 into "discriminates a behaviour" and "wording"; the second kind and the five
source-text tests are the finding's size. Then the owner's choice.

## State, 1 December 2026

The integrator's to do: sort the 102 assertions into "discriminates a behaviour" and "wording"; delete the wording-only ones and the five tests that match source text, keep message matches that tell one refusal from another. Not started.

## Closed, 2 December 2026: sorted

The 102 assertions, one by one (`sort.tsv` beside this file): 100 tell one outcome from another,
which is what a test must do when JavaScript errors carry no code: a refusal's reason among the
several the same call can give (75 `throws`, `rejects` and fixture rejections), the failure that ended a page or a
process, a guest program's own result line, the number or the module a notice names. Two were
wording alone: `test/npm-browser.mjs` matched the text of two of `docs/npm.md`'s commands before
running them; running them is the test, and the two matches are deleted. AGENTS.md's rule stands
as written: an error message that tells refusals apart is not prose.

The five source reads, each kept for a reason:
- `test/dolly.artifacts.mjs` (`page/kernel-plugin.mjs` has no `fetch`, XHR, `eval` or `Function`):
  a security lint of the one loader, as the browser-API allowlist is.
- `test/amy-browser.mjs` lowers the package quota by patching `transport.mjs` as the test serves
  it, to test amy's answer past the quota without 1,024 installs; the match only guards the patch.
- `test/host-modules.test.mjs` reads each module's operation range from its `kernel.c`, where the
  range is defined, to check that no two claim a number.
- `test/preparation-cache.test.mjs` runs `prepare-zig-native.sh` up to its key; moving the key to a
  file of its own would change a seed script's inputs and rebuild zig-native for no behaviour.
- `test/npm-browser.mjs`: the two matches above.
