# Branches that were ready or decided and are not in 0.1.12

- STATUS: OPEN
- PRIORITY: 240
- TAGS: core,page,0.1.13

## State

26 December 2026: listed before 0.1.12's freeze, because Seven Kingdoms' mended test (cad0fe21b) had lain ready for a day
and nobody had merged it. The coordinator decided each. Merge from the top; `round/next-core` (be2d929ab) holds the others that were put off.

| Branch | Commit | What | Before it goes in |
|---|---|---|---|
| `fix/ladybird-dialogs` | 3e71e782c | One page's question was answered for another (security) | Its test green in both browsers; builds `ladybird-whitney`. `swarm/web-ladybird-next-safe` mends the same: merge one |
| `next/start-once` | febbdd53e | A start checks and unpacks each pack once | R3 passed it on 25 December; it changes `page/packaged-snapshot.mjs`, as the late store's mend does |
| `next/package-end` | 69c6dfa63 | A package's kept packs, and a clean failure | reading |
| `next/touch-row` | 2e6ae0cdc | The page's row of buttons is too low for a finger | its test ran once |
| `next/touch-share` | af566bc13 | Two fingers, one of them moving | reading |
| `next/pointer-share` | 7a4378aaf | The pointer's shared state; carries most of `next/touch-share`'s lines by commits of its own | reading |
| `test/boundary-guards` | 1b39026b2 | `gpu-worker.test.mjs`, the last of its six files | written for the Worker's mailbox of before 25 December; bring it to today's (R1 or R3) |
| `next/file-drop-docs` | 5db52cebf | A dropped file the browser cannot read is one refusal | builds `dolly-docs` and what stands on it |

`next/npm` (128c61893) stays out: the README was written again since. `fix/readme-npx` (2a088062a) is moot: the README's first command has
been `npx -y @daugasauron/dolly-build init` since.

How it was listed: `git for-each-ref --no-merged round/unlock` since 24 December, 284 branches, held against `round/next-core` and,
for the small ones, by the lines the version lacks. Not every branch was read.

## Done when

Each row is in a version or turned down here with the reason.
