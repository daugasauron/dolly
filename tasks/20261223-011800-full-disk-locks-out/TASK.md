# On a full filesystem programs fail to read or start: the kernel's 128 MiB reserve is compiled away

- STATUS: OPEN
- PRIORITY: 95
- TAGS: kernel,fs,0.1.12

- Filled by one big file (one probe, Chrome, 2 GiB kernel): `ls` and `rm` run, deleting the file recovers everything; only
  `cat /proc/memory` failed. Filled to the last few KB: `cat` failed on every file tried, and Firefox refused to start a
  program. An agent in the session hears "no space left". Found by swarm agent 06 (`company-full`), whose longer probe is queued.
- Likely cause: `reallocate_leaving_reserve` in `kernel/fs.c` allocates 128 MiB, checks it and frees it, and nothing reads it.
  C lets a compiler drop such a pair with its NULL check. Agent 06 finds the number once in the shipped `dolly.wasm`, in
  `fits()`, which only larger growths ask.
  Clang 24 drops it from the same four lines compiled for wasm64 at -O2, and keeps it with `volatile`.
- Proposed: `void *volatile reserve`, or asking `fits()` there too. Not proven: agent 06's trial kernel is queued.
- A kernel change rebuilds every image: it waits for the next core batch, with `sort-options-after-key`.
- Done when: `test/cases/fs-growth.json` fills with ordinary writes and then runs `cat`, fails on 0.1.11's kernel and passes
  on the new one, and `company-full` passes in both browsers.
