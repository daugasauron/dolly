# A misspelt key in boot()'s network policy opens the network, and nothing says so

- STATUS: CLOSED
- PRIORITY: 240
- TAGS: audit,boundary,http,npm,security

## State
Found by reading, 24 December 2026, at main 069e5a4c0. The policy was run in Node alone (`work/swarm/audit/scratch-A2/policy-keys.mjs`), no
page was. Nothing is changed. Still so on round/0.1.12 (edf841846).

## The finding
This is no way out for a guest: it is an embedding page that believes it has a policy and has none. `boot()` takes its options apart by name
and looks at no other key (`page/browser.mjs:75`), `pageNetwork` reads `embedding.policy` (`page/network.mjs:16`), and no policy means any URL
(`page/http-policy.mjs:172`). Printed by the script:

| What the page wrote | Result |
| --- | --- |
| `http: { rules: [...] }`, without `policy` | any URL is admitted |
| `policy: {...}` beside `http`, not in it | any URL is admitted |
| a rule with `pathprefix: "/v1/"` | `/admin` of that origin is admitted: the default is `"/"` (`:78`) |
| the same with `pathPrefix` | `/admin` is refused |
| `policy: { rule: [...] }` | all refused: this one is safe |

An image whose recipe has `HTTP` rows is still narrowed by them, so a site `dolly-build` wrote is not open. An image that declares none is.
The mistake is easy: `docs/http.md` shows one example, and no document lists a rule's keys. `pathPrefix`, `maxRequestBytes`,
`maxResponseBytes`, `timeoutMilliseconds` and a relay's `credentialHeaders` are named only in the code.

Beside it, in the same file: a relay "gets no credential header the embedding did not name for it" (`:138-139`), but only six known names are
taken off (`:162`). With a rule that names `private-token` (GitLab's) and a relay that names nothing, the relay gets the token; with
`authorization` it does not. A relay cannot name `private-token` either: that throws (`:152`).

## Ways to reconcile
1. **Recommended:** refuse a key that is not known, by name, in `boot()`'s options, `http`, `policy`, a rule and a relay. One small function used
   five times. A table of the keys in `docs/http.md`. For relays: take off every header the rule admits by name and the relay does not name, and
   let a relay name any header. Page only; rebuilds no image. A page that passes a stray key today then fails at once, with the key's name.
2. Say in the console that a page has no policy. Cheaper, but the site itself has none, and a warning is not read.

## Done when
- Each wrong spelling above makes `boot()` fail with the key's name (`test/http-policy.test.mjs` for the policy's own).
- `docs/http.md` lists every key the code reads.
- A header a rule names reaches a relay only if the relay names it too.

Closed, 27 December 2026. In the release: `boot()` refuses a key it does not know and names it; tests in http-policy.
