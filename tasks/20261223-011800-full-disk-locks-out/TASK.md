# On a full filesystem programs fail to read or start: the kernel's 128 MiB reserve is compiled away

- STATUS: OPEN
- PRIORITY: 95
- TAGS: kernel,fs,0.1.12

- What breaks varies from run to run. Three probes filled a 2 GiB kernel the same way: Chrome lost only `cat /proc/memory`;
  Chrome again refused nearly every program, `ls` and `cat` too, for about two minutes; Firefox lost nothing. In all three the
  agent deleted the file when asked, and everything ran again. Found by swarm agent 06 (`company-full`).
- Likely cause: `reallocate_leaving_reserve` in `kernel/fs.c` allocates 128 MiB, checks it and frees it, and nothing reads it.
  C lets a compiler drop such a pair with its NULL check. Agent 06 finds the number once in the shipped `dolly.wasm`, in
  `fits()`, which only larger growths ask.
  Clang 24 drops it from the same four lines compiled for wasm64 at -O2, and keeps it with `volatile`.
- Proposed: `void *volatile reserve`, or asking `fits()` there too. Not proven: agent 06's trial kernel is queued.
- A kernel change rebuilds every image: it waits for the next core batch, with `sort-options-after-key`.
- Done when: `test/cases/fs-growth.json` fills with ordinary writes and then runs `cat`, fails on 0.1.11's kernel and passes
  on the new one, and `company-full` passes in both browsers.
