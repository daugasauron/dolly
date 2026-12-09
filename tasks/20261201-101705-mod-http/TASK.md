# Module review: http@0, HTTP(S) requests under the page's policy

- STATUS: CLOSED
- PRIORITY: 320
- TAGS: modules,host-modules

The owner (2026-12-01), on the audit's question about trusted code: "I want you to investigate and improve each module separately. Some modules should be more stable than others, if there's some weird one it doesn't matter much, GPU is mostly for show at this point, but runtime and display are very important."

Stability wanted: high: the one network edge (AGENTS.md).

## What it owns ([`host/http/module.json`](../../host/http/module.json))

Imports: `env.dolly_http_dispatch`.

- `host` (59 lines): [`host/http/http.mjs`](../../host/http/http.mjs)
- `files` (390 lines): [`host/http/broker.mjs`](../../host/http/broker.mjs), [`host/http/local-services.mjs`](../../host/http/local-services.mjs)
- `kernel` (338 lines): [`host/http/kernel.c`](../../host/http/kernel.c)
- `client` (207 lines): [`host/http/client.c`](../../host/http/client.c)
- `contracts` (78 lines): [`host/http/dolly-http-0.wat`](../../host/http/dolly-http-0.wat)
- `headers` (197 lines): [`host/http/http.h`](../../host/http/http.h), [`host/http/http-abi.h`](../../host/http/http-abi.h)


## The review

What the module gives and to whom; whether each file it names is its own; its open tasks
(`tatr ref`, `grep -rl http@ tasks/`); its tests and what they leave out; defects found.
Fixes that stay inside the module are made and tested in both browsers; a change to its contract
or to another module is written here for the owner, not made.

## Done when

A dated State here says what was reviewed, what was fixed (commits, tests) and what is left.

## State, 1 December 2026 (night review)

Read `host/http/broker.mjs`'s checks: argument and record caps (`E2BIG`), response byte counter and limit, `credentials: "omit"`, redirects only where the rule says `followRedirects` under the default policy, refusals counted and shown. 20 tests name it, the most of any module. No change. `docs/http.md` rewritten from these.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 1 December. No review was made since the owner's request of 1 December. When reviews resume, runtime@0 and display@0 come first (the owner: "runtime and display are very important").
