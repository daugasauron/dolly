# A loaded library's thread-locals are never freed when a thread ends

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: core,dso,libc,memory,donna,0.1.12

Found by Codex (22 December; codex-evidence.md): with NumPy imported in an embedded Python, 256 jobs on
256 new threads leave 12 MiB of the allocator's blocks after every join, against 48 KiB for the same jobs
on one thread; a thread that only does arithmetic leaves as much once NumPy is loaded. A small plugin:
1,024 joins leave 1,024 addresses, in Chrome, Firefox and Donna. host/dso/process.mjs:192-198 and
Donna's src/dso.rs:782-805 give each thread the libraries' thread-locals and nothing takes them back.

Triage: the next libc and loader batch, not 0.1.11: it needs many threads over a library with
thread-locals, no program of the workspace is known to do so, and the program's end frees all of it.
Wanted: the block freed after the thread's destructors and its join, on both hosts, with the plugin's
1,024 joins as the test.

Closed, 27 December 2026. Not done: a leak of a loaded library's thread-locals, small and until the program ends.
