# Using a directory that was removed can end the session, and a file made in it is never given back

- STATUS: OPEN
- PRIORITY: 270
- TAGS: audit,core,kernel,bug

## State
Found by reading, 24 December 2026, at main e65e5edec (kernel, libc, include and abi are the same on round/0.1.12). Nothing is changed.

Proven outside the browser: `kernel/fs.c` as it is, compiled with gcc's AddressSanitizer and seven stub functions
(`work/swarm/audit/scratch-A1/t.c`; `./t` and `./t x`). Not run in a browser: what a freed block holds there, garbage or a trap, is a guess.

## The finding
**1. Use after free.** A directory points to its parent (`kernel/fs.c:86`, set at 244) and holds nothing for it. `unreferenced` (175) frees a
removed directory nobody has open, even while a removed child of it is still a process's working directory or open. Then `..` follows the
freed block: `walk_path` (line 308), `getdents64` at position 1 (`named = directory->parent`), `inside`.

    mkdir -p /tmp/a/b; cd /tmp/a/b; rm -rf /tmp/a; ls ..

AddressSanitizer: "heap-use-after-free ... in walk_path fs-copy.c:313", freed by `unlinkat`. A trap in the kernel ends every program and the session.
Build scripts do this: remove a tree while a shell or a server stands in it. The closed task 20261008-134330-deleted-cwd saw the same steps and mended only Slop's `cd`.

**2. A leak.** `openat` with O_CREAT, `mkdirat`, `symlinkat`, `renameat2` and `dolly_fs_input_file` insert into the walked directory without asking
whether it still has a name. Linux gives ENOENT. Here the file is made; when the last user leaves the directory, `destroy` (164) frees its index but
not its entries or their nodes. 1 MiB written that way stayed in `file_bytes` after both descriptors were closed (`./t x`), until the tab closes. A program
that goes on writing files there fills the filesystem with what nothing can list or remove.

## Ways to reconcile
1. Recommended, `kernel/fs.c` alone, about ten lines: a directory counts as a user of its parent (`opens`) from `insert` until it is destroyed or moved, and
   `destroy` lets its parent go; `insert` answers ENOENT when `directory != root && directory->named == NULL`. A removed directory is empty and
   stays so, which mends the leak. `renameat2` must check before it takes the replaced name (see 20261222-001023-rename-loses-old-file). A kernel change: every image.
2. On removal, point `..` at the root. Smaller, but `ls ..` then shows the root, which Linux does not.

## Done when
A core test does the five steps above in both browsers and the shell lives, and `touch x` in a removed directory says "No such file or directory".

## Done on round/core, 25 December 2026

`kernel/fs.c`: a directory holds its parent while it lives, and nothing is made in a directory that has no name (ENOENT). Checked with the kernel
compiled natively under address checks: the old one fails there with a use after free in `walk_path`, the new one does not; 2,297 random sequences
of 300 file calls gave the same answers as Linux. `test/cases/shell.json` does the steps above in the browser.
