# A replacing rename that runs out of kernel memory loses the old file

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: core,kernel,data-loss,0.1.12

Found by Codex (22 December, at 3fdb9840f; codex-evidence.md: patch, fixture, results). kernel/fs.c's
renameat2 takes the replaced name out of its directory before insert(), whose allocation can fail:
the call returns ENOMEM, the source stays, the old destination is gone; a program that then deletes
its temporary file has neither. The real fs.c under ASan/UBSan with every allocation failed in turn:
12 of 20 failures lose the old file. Inserting first and taking the old entry after loses none of 24.

Triage: first item of the next core batch, not 0.1.11. It needs the kernel's own allocator exhausted
during the rename; ordinary growth stops earlier, at ENOSPC with 128 MiB kept, and nobody has seen
it happen. The fix changes the kernel, so it rebuilds every image (6.6 hours), and 0.1.11's have
just been built and tested on this one.

Wanted: the patch, with its fixture as a Node test like test/poll-packet.test.mjs (native, fs.c as it
is, each allocation failed in turn, both names kept).

Closed, 27 December 2026. In the release: 93c7356a7.
