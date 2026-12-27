# Upload and packages carry the same file transfer twice

- STATUS: CLOSED
- PRIORITY: 90
- TAGS: audit,core,upload,packages,cleanup,parked

## State
Found by reading, 24 December 2026, at main 069e5a4c0. Not run. Nothing is changed. Still so on round/0.1.12 (edf841846).

## The finding
Both bring a file from the page into the filesystem in pieces of 1 MiB, and `dolly-packages-0.wat:9-10` says so itself ("does
(dolly-upload-0.wat)"). It is written twice on both sides:

- Kernel: `host/upload/kernel.c:77-155` and `host/packages/kernel.c:75-152`. Temporary file, wait for a piece, wait for a session's save, check
  the lengths, `ftruncate`, the write loop, `consumed` and its notification, close, look again that nothing came to the path, rename. 46 of the 78 lines are
  the same but for the prefix of a name.
- Page: `host/upload/transport.mjs:31-65` and `host/packages/transport.mjs:33-83`: `publish`, `retired`, `retire`, `close`. The first ten words of the mailbox
  have the same numbers; SIZE_HIGH is word 10 in one and 12 in the other.

The cost so far: each change is made twice (64-bit sizes, the wait for a save and the wake by notification are in both). And they part where a program sees
it: a second upload is EBUSY (`upload/kernel.c:82,85`), a second package waits (`packages/kernel.c:77,110`).

## Ways to reconcile
1. Recommended: `kernel/file-transfer.c` with begin, take one piece, finish and cancel, and one `publish` for both page sides. Upload keeps its name record,
   packages its progress and its pin. About 80 lines less. Kernel: every image, so with a batch, never alone.
2. The page half only, now: about 25 lines, rebuilds nothing.
3. Leave it: two users, both settled. Reasonable until a third module brings files in.

## Done when
One function writes a piece into a temporary file and one renames it; the tests of both modules pass unchanged.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
