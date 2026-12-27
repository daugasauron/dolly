# Thirteen places where a contract or a document says what the code no longer does

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: audit,docs,abi,boundary,parked

## State
Found by reading, 24 December 2026, at main 069e5a4c0. Not run. Nothing is changed. Still so on round/0.1.12 (edf841846).

## The finding
AGENTS.md makes the WAT files the contract and `docs/browser-boundary.md` the map a reviewer checks. These rows mislead one:

1. `host/packages/dolly-packages-0.wat:14-15`: a directory other than the page's "is refused (EACCES)" and the policy "does not judge it here
   yet". It is judged and served since fdfea7188 (`host/packages/transport.mjs:83-104`, `docs/browser-boundary.md:62`).
2. The same file, line 16: "at most MAX_SIZE bytes". No MAX_SIZE exists; the size is 64 bits.
3. `host/html/dolly-html-0.wat:6-7`: the popup is "a frame of an opaque origin". Since 072d880a8 it has the page's own origin, without scripts
   (`host/html/html.mjs:59-68`, `allow-same-origin allow-forms`). The most important one: the contract claims a wall that is not there. The
   code itself is sound as read: the page builds the frame from an allowlist and nothing in it runs.
4. The request quota was removed in 81d6853b6, and its leftovers were to follow in a core round: `host/http/dolly-http-0.wat:47` (EDQUOT),
   `host/http/http.h:57,105`, `host/http/libcurl.c:408,1172`. No code answers EDQUOT.
5. The same quota in words: `page/network.mjs:10,43,65`, `docs/browser-boundary.md:62`, `host/README.md:75` ("counts"), and AGENTS.md:73-76
   ("same policy and count", "quota"). Only a statistic counts requests. AGENTS.md is the owner's to change: today it asks for
   a quota policy that he took out.
6. The gpu's quotas: AGENTS.md:180-181 speaks of "existing buffer quotas", `host/gpu/worker.mjs:4,57,72,240,523` of quotas that objects are
   charged to. The limits went with task 20261202-231820-limits; bytes are counted, nothing is refused by a quota. The error "GPU object quota"
   (`worker.mjs:1617-1620`) only says that an id was used before, and `insert` checks the same again.
7. `abi/dolly-browser-0.wat:24` sends the reviewer to `host/http/policy.mjs`; the file is `page/http-policy.mjs`.
8. The same file, lines 5-7: "every i32 result is zero or a negative error". `dolly_html_dispatch` returns a length.
9. `docs/browser-boundary.md:42`: "512 sockets". Sockets have no limit since 328cb71a5, as `docs/process-model.md` says.
10. The microphone: `docs/browser-boundary.md:27,55`, `docs/host-modules.md:39`, `docs/audio.md:4,10,16` and `dolly-browser-0.wat` name the
    browser's prompt alone. A session that switched the module on is asked by the page first (`host/microphone/microphone.mjs:28-51`).
11. `docs/browser-boundary.md:109-113`: the count of trusted lines is "counted at each release" and stops at v0.1.9; 0.1.10 is released.
12. `abi/dolly-pty-0.wat:27` and the comment at `kernel/process-kernel.c:3223`: `dolly_process_take_raised` delivers a terminal's signals. No such
    function exists; the supervisor's contract has `next_event`.
13. `libc/musl/src/thread/dolly/pthread_create.c` and `programs/commands/nproc.c` name `host/threads/pthreads.c`, which is gone.

7, 12 and 13 came from listing every name and file the contracts, the host docs and the core sources mention and looking each up; that list has no others.

Also `docs/host-modules.md` and `host/README.md` each describe the fields of `module.json`; the first lacks `provides`, `dependencies`, `process`,
`processWorker`, `tools`, `package`, `fixtures`, `ccExports` and `files`.

## Ways to reconcile
1. Recommended: the words that rebuild nothing now (5 to 6 in page files, 9 to 11, and one table of fields with a link from the other), and
   the WAT and C lines (1 to 4, 7, 8, 12, 13) in the next core batch, since a changed contract may change the seed's inputs. Check that before
   splitting: a contract nobody's image includes can go at once.
2. Leave 11 and stop counting: a table that is not kept is better gone.

## Done when
Each of the thirteen says what the code does, and `git grep -n "EDQUOT" host` finds nothing but the errno table.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
