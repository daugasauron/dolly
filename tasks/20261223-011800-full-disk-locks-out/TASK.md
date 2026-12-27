# On a full filesystem programs fail to read or start: the kernel's 128 MiB reserve is compiled away

- STATUS: CLOSED
- PRIORITY: 95
- TAGS: kernel,fs,0.1.12

- The released kernel, filled to the last 4 KB by small writes: 6 of 8 programs fail in every one of six runs (three in each
  browser), also after `rm -r`. Filled by one large file: 1 of 8 fails. Found and measured by swarm agent 06.
- Cause, proven with one word as the only difference: `reallocate_leaving_reserve` in `kernel/fs.c` allocates 128 MiB, checks it
  and frees it; clang drops the unused pair with its check. `void *volatile` brings it back, but costs every session 154 MiB.
- Remedy, on `swarm/company-full-disk` (e1ab2704e): every growth asks `fits()`, and `kernel/malloc.c` keeps a running count of the
  bytes in use, so nothing walks the heap. No program fails when full, no memory at boot, no slower writes; the count equals
  dlmalloc's own at seven points in each browser. Three rounds agree; the
  new `fs-growth` step passes 10 of 10 with it and fails twice of two on the released kernel (Chrome). No image is built with it yet.
- Left for another remedy: when free memory lies in holes smaller than a file's 1 MiB blocks, `fits()` counts it as room and the
  file grows into the reserve; a pipe of three programs is then refused memory for a mailbox. The released kernel does the same.
- A kernel change rebuilds every image: it waits for the next core batch, with `sort-options-after-key`.
- Done when: `test/cases/fs-growth.json` fills with ordinary writes and then runs `cat`, fails on 0.1.11's kernel and passes
  on the new one, and `company-full` passes in both browsers.

Closed, 27 December 2026. In the release: 01d4227dc.
