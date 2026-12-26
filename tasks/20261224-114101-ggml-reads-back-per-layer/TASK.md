# Each stop of the card for a layer's numbers costs a program with ggml about 60 ms in Dolly

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: gpu,performance,llm,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** `thought` shows, after each word of a language model, what every one of its layers would say next. llama.cpp's way to look into a model is a callback per tensor (`cb_eval`): ggml then
computes up to that tensor, waits for the card and hands the numbers over. For 24 layers that is 24 submits, 24 waits and 24 reads of 4 KB a word. Natively nobody minds. In Dolly each goes from the program's Worker to the page's
device and back, behind whatever else is drawn, and a word took over two seconds.

**Measured** (24 December, Chrome on the RTX 5070, Qwen3.5 0.8B, 24 layers, 248,320 words known; the wall is drawn meanwhile. `thought-model` times itself. Plays, not measurements: up to four plays shared the card, write load 35 to 45)

| ms a word, the model writing on | the model | reading the layers | together | words |
|---|---|---|---|---|
| a stop per layer, all scores read back (24 MB) (11:21) | 1,692 | 468 | 2,160 | 12 |
| states kept on the card, the likeliest eight chosen there (1.5 KB) (11:38) | 240 | 272 | 511 | 48 |

- So a stop costs about 60 ms here: (1,692 - 240) / 24. Natively on two cores of the processor both ways take 20 to 30 ms for the model: the answers are the same but for rounding.
- What is left is still two or three waits a word, and each lies behind the wall's own frames (25 to 48 ms a frame in these runs).
- Not measured: a stop alone on a card nobody else uses, and how much of it is the Worker's way, how much the browser's map, how much the queue.

**How thought went round it, in its own source.** llama.cpp can write the input of every layer into one buffer on the card (`llama_set_embeddings_layer_inp_dev`), and ggml has `soft_max`, `top_k` and `get_rows` for WebGPU. One graph
more after each batch gives the eight likeliest words of all layers, and only those come back. Typed words go eight at a time.

**Who pays it.** Every program that stops the card for small numbers: `cb_eval` in any use of llama.cpp (importance matrices, probes, tests), a sampler on the processor (one read of 1 MB a word), layers that ggml's WebGPU backend cannot
compute and the scheduler sends to the processor in between (each such layer is a stop there and one back), and tina's `device.read` in a loop.

**What it would unlock.** Models with a layer or two that only the processor can compute; words from local models without the wait for each; tools that look into a model.

**Ways to do it**
1. To measure one stop first, in parts, on a quiet card: submit, wait, map, copy, wake the program. Without that nobody knows which of the next two helps.
2. Several reads in one stop: a program says all it wants of a batch and waits once. ggml has the hook, and its WebGPU backend leaves it empty (`get_tensor_async = NULL`, ggml-webgpu.cpp:4240 at 1579b025); the loop over layers would then wait once instead of 24 times.
3. To write in the local-llm package's README what a stop costs, so that the next program chooses on the card from the start.

**How to know it's done.** A program of thirty lines that reads 4 bytes back 100 times prints the time of one; and `thought` before `swarm/mojo-app-thought-2` (4bb2ff50d) takes under 600 ms a word.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
