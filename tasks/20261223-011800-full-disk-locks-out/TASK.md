# A full filesystem locks the person out: the kernel's 128 MiB reserve is compiled away

- STATUS: OPEN
- PRIORITY: 95
- TAGS: kernel,fs,0.1.12

- Once files fill the memory, other programs cannot read files and some do not start; seen in Chrome and Firefox with a
  2 GiB kernel (swarm agent 06, `company-full`). An agent in the session does hear "no space left".
- Likely cause: `reallocate_leaving_reserve` in `kernel/fs.c` allocates 128 MiB, checks it and frees it, and nothing reads it.
  C lets a compiler drop such a pair with its NULL check. Agent 06 finds the number once in the shipped `dolly.wasm`, in
  `fits()`, which only larger growths ask.
- Proposed: `void *volatile reserve`, or asking `fits()` there too. Not proven: agent 06's trial kernel is queued.
- A kernel change rebuilds every image: it waits for the next core batch, with `sort-options-after-key`.
- Done when: `test/cases/fs-growth.json` fills with ordinary writes and then runs `cat`, fails on 0.1.11's kernel and passes
  on the new one, and `company-full` passes in both browsers.
