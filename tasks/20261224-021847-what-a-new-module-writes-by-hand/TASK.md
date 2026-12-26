# A new host module writes by hand about a hundred lines that its contract already fixes

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: audit,core,host-modules,architecture,parked

## State
Found by reading, 24 December 2026, at main 069e5a4c0. Not run. Nothing is changed. Still so on round/0.1.12 (edf841846).

## The finding
What each kind of module repeats, and what `motion@0` (branch `swarm/motion-0`, 90 lines of kernel C, 126 of page code, 20 of WAT) had to write:

**Modules that lease a device** (audio, microphone, nena). Their `kernel.c` are 18, 18 and 19 lines, the same but for the name: the array of
replies, the leases, the import, the mailbox's address, the table row and the module row. The page file repeats the same constants as
a `lease` record, and the `X-request` and `X-revoke` handlers. The gpu uses the kernel half with a bridge of its own, and there the two part:
- `host/gpu/bridge.mjs:21-23` writes 64 and the words 0, 3 and 4 as numbers, where `host/runtime/lease-bridge.mjs` uses `DOLLY_DEVICE_REPLY_*`.
- Switched off, a waiting call of the gpu ends in EIO (`bridge.mjs:23`), one of the others in ENOSYS (`lease-bridge.mjs:42-43`), as every later call does.

**Modules with a mailbox** (input, touch, display, clipboard, upload, packages, motion). Each writes: the struct and its address export; in the
Worker the check that the address is whole, aligned and inside memory; an ENABLED word set at start and cleared at dispose; a lease word reported at the service
tick; `serviceOnNotify` and its undoing. In motion that is much of the Worker side. The check of the
address is a boundary check, and it is written twelve times (`git grep -in "invalid.*mailbox" host`), each a little differently, though
`page/worker-image.mjs` has `checkedMemoryRange` for the same.

**Files under /dev** (input, touch, motion): close, receive, send refused, poll, and who may open it. The third copy is in motion.

**Who holds the screen**: see A5-lease-stack-four-times. The gpu has a fifth form (`host/gpu/kernel.c:16-41`), motion a sixth: any opener under
the foreground program. The November decision that display's and input's stacks share too little to join (20261112-074512-audit-hygiene:87-88)
was made when there were two.

Decided before and not raised again: the clients' `call()` stays in each client (audit-hygiene, item 9).

Unexplained differences between modules that a new author has to guess at:
- **Errors in C.** Audio, microphone, gpu and nena return -1 and set `errno`; clipboard, input, touch, display, http, download, upload, html and packages
  return the negative number. Neither `host/README.md` nor `docs/host-modules.md` says which is the rule. A caller who
  tests `errno` after `dolly_clipboard_*` reads an old one.
- **A second user.** Upload answers EBUSY (`host/upload/kernel.c:82,85`); packages, download and html let it wait (`host/packages/kernel.c:77,110`).
- **A hidden page.** The gpu presents nothing and motion stops listening; audio and microphone go on, with no word on why.

## Ways to reconcile
1. Recommended, small and in order of worth: (a) `host/README.md` states the rules for errors, a second user and a hidden page, and new modules
   follow them; (b) `checkedMemoryRange` (or one helper on it) given to every Worker side and used for its mailbox; (c) the gpu's bridge takes
   the named words and ENOSYS. (b) and (c) are page only and rebuild nothing.
2. With a core batch: a macro `DOLLY_LEASED_DEVICE(audio, AUDIO)` in `kernel/device-lease.h` for the three equal files (about 35 lines less), and one
   "device file" helper for input, touch and motion. Kernel, so every image.
3. Generate the kernel side from `module.json`: rejected as read. Three equal files of 18 lines do not pay for a generator.
4. Change the four `errno` clients to the negative form: every program that uses them changes; not worth it alone.

## Done when
The three rules are written, and `git grep -n "invalid .* mailbox\|Invalid .* mailbox" host` finds one place that checks an address.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
