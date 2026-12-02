# Doc and comment rot found by the audit: thread limits, the Save button, task ids in comments

- STATUS: CLOSED
- PRIORITY: 130
- TAGS: audit,docs

From the audit of 2026-12-01 (`work/audit-1201/REPORT.md`). Of 25 concrete claims checked in
`docs/architecture.md`, `process-model.md`, `dollyfile.md`, `sessions.md` and `embedding.md`, 23
hold (`work/audit-1201-evidence/core/q7-doc-claims.tsv`); 582 links, 0 broken. The two that do
not:

- `docs/process-model.md:500-501`: threads "at most 32 per process and 64 in total". The code:
  64 a process in the kernel's table (`host/threads/kernel.c:12`), 128 Workers in the page
  (`host/threads/threads.mjs:8`); the same document's line 91 says 128. `891e9b739` changed
  line 91 and not line 500. The comment at `host/threads/pthreads.c:308-309` also says 32.
- `docs/sessions.md:16`: "**Save** or `Ctrl+Shift+S` stores a checkpoint"; the Save button went in
  `22e4fe3d9`, and line 29 of the same file says "The page shows no button for saves".

Comments that cite a task are back in code (`893134d78` had removed them): 10 by name or path in the
investigator's count, 4 by a `tasks/` path in `grep -rn "tasks/2026" kernel process page host programs include`, for
example `page/process-supervisor.mjs:609`, `host/threads/threads.mjs:50`. Task paths exist only
in this repository's history; AGENTS.md: "Good code documents itself".

`docs/` grew from 3,541 lines at v0.1.5 to 4,880; the core audit of 2026-11-07 found 16
contradictions and `105cd61cc` fixed them, so the rate is lower now, not zero.

## What would settle it

The three texts corrected to the code. Whether a number that code owns (a limit) should be
repeated in prose at all, or the doc should link the constant, is the owner's call: both rotted
lines are repeated limits.

## State, 1 December 2026

The integrator's to do: the docs were rewritten on 1 December (`5602c45d4`; the thread limits now come from the code, and sessions.md no longer has the Save button); check both claims again, fix `host/threads/pthreads.c:308-309`, and remove the task paths from code comments. Not started.

## Closed, 2 December 2026

- `docs/process-model.md` no longer states a thread limit, and `docs/sessions.md` no longer has a
  Save button: the documentation rewrite of 1 December (`5602c45d4`) removed both.
- `host/threads/pthreads.c`'s "32 Workers per process" goes with the file: arch-06's seed switch
  (`feature/libc-seed`) deletes it, and the next round builds that.
- No comment in `kernel`, `process`, `page`, `host`, `programs` or `include` cites a task by path
  or id now (seven did); each keeps what it says of the code.
