# Local models

Upstream llama.cpp runs as an ordinary wasm64 process over the core `gpu@0`
interface, serving open models to Pi with no browser model loader, local server
or remote fallback.

## Images

- `pi-local`: Pi with a choice of models for the visitor's graphics card. Requires WebGPU.
- `pi-llm`: Pi with a provider for models `dolly-llama` runs in the tab (`gpu@0`).
- `llama-cpp`: llama.cpp's libraries with ggml's WebGPU backend; they need `gpu@0`.
- `llama`: `dolly-llama`, serving a GGUF model over stdin and stdout on `gpu@0`.
- `qwen3.5-2b`: Model package: Qwen3.5-2B weights, description and license.
- `lfm3`: Model package: LFM3-1.7B weights, description and license.

Open `/pi-local/`. Nothing is downloaded yet: Pi shows four models with their size, the
graphics memory they need and a word on each, the recommended one first and larger ones
below. Enter takes one: Pi asks the card for that much memory, downloads the model into the
tab with its progress (Esc stops it), puts it on the card and offers a few things to try.
A model comes by `amy install` where it has a package, else from its publisher's Hugging Face
repository. Without WebGPU, Pi says so in place of the list.

In Pi, `/local` shows the same list for another model, and for the one in use:

- **Context**: how much it keeps in mind, with the memory each size takes. It starts with
  32,768 tokens where the card has the room, else 16,384. The longest answer (a quarter of it,
  at most 8,192) and Pi's compaction follow it.
- **Settings**: sampling and the longest answer.
- **Take the model off the card**.

`/model` and `/thinking` are Pi's own: any provider's models, and reasoning on or off. Build with
`npm run image -- pi-local`.

| Model | Install | Download | GPU memory, f16 / f32 | Task, Chrome / Firefox | Tokens/s, Chrome / Firefox |
| --- | --- | ---: | ---: | ---: | ---: |
| Qwen3.5-2B | `qwen3.5-2b` | 1.40 GB | 2.1 / 2.3 GB | 8 of 8 / 4 of 4 | 63 / 5 |
| LFM3-1.7B | `lfm3` | 1.10 GB | not run / 2.1 GB | 3 of 3 / not run | 112 / not run |
| MiniCPM5-2B (2.6B parameters) | Hugging Face | 1.56 GB | 2.4 / 3.4 GB | 8 of 8 / 4 of 4 | 61 / 5 |
| Qwen3.5-4B | Hugging Face | 3.01 GB | 4.0 / 4.7 GB | not run again | 48 / 27, one short answer |
| Qwen3.5-4B Q8_0 | Hugging Face | 4.48 GB | not run / 5.9 GB | 1 of 1 / not run | 58 / not run |
| Qwen3.5-9B | Hugging Face | 5.68 GB | not run / 6.5 GB | 1 of 1 / not run | 48 / not run |
| Ministral 3 8B | Hugging Face | 5.20 GB | not run / 10.0 GB | 1 of 1 / not run | 47 / not run |
| Gemma 4 12B (Google's Q4_0) | Hugging Face | 6.98 GB | not run / 9.4 GB | 1 of 1 / not run | 35 / not run |
| Qwen3.8-27B IQ2_XXS | Hugging Face | 7.21 GB | not run / 9.7 GB | 1 of 1 / not run | 4 / not run |
| Qwen3.5-9B Q8_0 | Hugging Face | 9.53 GB | not run / 9.6 GB | 1 of 1 / not run | 43 / not run |

Q4_K_M weights unless named, 16,384 tokens of context, thinking off, on an
NVIDIA RTX 5070. GPU memory is Chrome's peak in `nvidia-smi` with one model
loaded; an integrated GPU shares system memory. The task: list a directory,
write a C program, compile it, run it and report its output
([measurements](../../tasks/20261005-215557-local-models/TASK.md), and for the
4B [these](../../tasks/20261023-160001-local-models/TASK.md)). The
4B, measured there with 3-bit weights (Q3_K_S, 33 tokens/s), completes more of
the longer tasks than the 2B at less than half its speed; its row here is the
Q4_K_M package, installed with `amy` and asked one question
([measurements](../../tasks/20261202-231820-limits/TASK.md)). The rows of
LFM3 and of the models after Qwen3.5-4B are llama.cpp v1.1.1's, by
[`test/measure-models.mjs`](test/measure-models.mjs)
([measurements](../../tasks/20261209-195355-local-models/TASK.md)), those of
the last three downloaded from Hugging Face by `/local`'s code at 7 to 9 MB/s
(16 minutes for Gemma 4 12B, 22 for the 9.53 GB Qwen3.5-9B Q8_0, which the
kernel then holds once: 11.3 GB with pi-local's image). MiniCPM5-2B came from
Hugging Face in 280 s in Chrome and 197 s in Firefox here, and its SHA-256 took
15 s more. LFM3 replaced LFM2.5-2.6B: on v1.1.1 each did the task at its first
attempt (LFM3 twice, LFM2.5 once) at about 110 tokens/s, and LFM2.5 took 1.2 GB
more of the GPU, read prompts at 450 tokens/s to LFM3's 730 and cannot stop
reasoning. LFM3 is under
the LFM Open License v1.0, whose text the package installs: commercial use is
licensed below 10 million US dollars of annual revenue.

## A model is a description

A model is `/usr/share/dolly/llm/ID.json` beside its weights; the provider
lists that directory and names no model. `pi-llm` holds every model's
description, so that `/local` lists them before they are installed, with the
licence texts they name (`/usr/lib/dolly-llm/licenses`); it installs no model
and chooses none, and `pi-local` names `qwen3.5-2b` in Pi's settings, which Pi
then offers first. A small model is a package too, for tests and offline use: it installs
the same description beside its weights and licence. The others are downloads:
this site does not redistribute them, and `/local` fetches the `source` file through the page's HTTP broker (Janis's
`fetch`), writes it as it arrives, continues it with a range request where it
broke off, and keeps it only if `sha256sum` gives the
pinned digest ([`model.mjs`](model.mjs)). Adding one is
[`models/ID.json`](models/), its `FILE` row in
[`Dollyfile-pi-llm`](Dollyfile-pi-llm) and its word in [`choices.json`](choices.json); a package adds its recipe and a row in
[`upstreams.json`](upstreams.json). The description holds what no upstream file
knows:

- `source`: the pinned upstream GGUF, its SHA-256 and its licence's file in
  [`licenses/`](licenses/).
- `packages`, `files`: what `amy install` takes, if the model is a package, and
  the weight files with their sizes. A model is installed when the files are there.
- `gpu`: GPU memory in GB measured with f16 and with f32 shaders.
- `pi`: a Pi model definition (Pi's `docs/models.md`), passed through:
  context, output limit, whether it reasons, and the publisher's sampling where
  the GGUF carries none. Ours is `repeat_last_n`, how many tokens back the penalties look: with upstream's 64 a long
  list could go round for ever, over the whole answer the model ran on in ever new words (Qwen3.5-2B).

[`choices.json`](choices.json) is `/local`'s own: which models it offers first, which it recommends,
a word on each, the default context and the graphics memory measured at each context size.
A size with no measured memory is not offered.

Everything else is the GGUF's, read by llama.cpp's own code in `dolly-llama`:
the chat template and its special tokens, the tool-call syntax, grammar and
parser, stop tokens, the thinking switch and `general.sampling.*` defaults.

A user's changes are Pi's files: `/model`, `/thinking` and the model chosen in
`/local` are saved in `~/.pi/agent/settings.json`, and `/local` writes
`modelOverrides` for provider `webgpu` in `~/.pi/agent/models.json`
(`samplingParams`: `temperature`, `top_p`, `top_k`, `min_p`, `repeat_last_n`, `repeat_penalty`,
`presence_penalty`, `frequency_penalty`, `seed`; `contextWindow`; `maxTokens`). Each request draws a fresh seed unless
`seed` pins one, and a changed `contextWindow` reloads the model at the next
prompt. Nothing is stored per machine: `dolly-llama --check` prints the shader
kind each time.

## GPU and precision

`dolly-llama` uses the adapter `gpu@0` grants, as the page's GPU indicator
names it. With `shader-f16` it runs llama.cpp's WGSL unchanged; without it
(Chrome on NVIDIA under Linux before driver 615.71, SwiftShader),
[`webgpu.cpp`](webgpu.cpp) widens the f16 shader code to f32 and the KV cache
stays f32, at the same speed on the RTX 5070. A shader that would need f16 in
a buffer fails naming `shader-f16`. No browser flag is needed beyond enabling
WebGPU ([GPU](../../docs/gpu.md#enabling-webgpu)); optionally, Chrome started
with `--enable-dawn-features=vulkan_enable_f16_on_nvidia` gets f16 on NVIDIA,
which saves memory.

## Key files

- [`Dollyfile-llama-cpp`](Dollyfile-llama-cpp), [`CMakeLists.txt`](CMakeLists.txt):
  unchanged llama.cpp, its WGSL and the chat and sampling sources of its
  `common` library, built in Dolly with CMake. `ggml-webgpu.cpp` is compiled
  with `__EMSCRIPTEN__=1`, upstream's only switch between a browser's WebGPU
  and Dawn's (whose toggles and native features `gpu@0` does not give): an
  exception kept by choice.
- [`webgpu.cpp`](webgpu.cpp), [`main.cpp`](main.cpp): the WebGPU C adapter for
  the functions this backend uses, and the `dolly-llama` command. Each stdin
  line is the request `llama-server` takes at `/v1/chat/completions`; stdout is
  the event stream it would answer with. A field it does not implement is an
  error naming it. It keeps the previous request's matching prompt prefix, so
  agent turns evaluate only new tokens, and logs each request's token counts
  and times to `~/.cache/dolly-llm/engine.log`.
- [`local-model-provider.js`](local-model-provider.js), [`client.mjs`](client.mjs),
  [`model.mjs`](model.mjs): the Pi extension. Pi's own OpenAI chat-completions
  adapter talks to the engine through a `fetch` bound to its pipes; the
  extension adds `/local`. One engine serves every session of a Pi process.
  A small model can go in circles: a tool call that gave the same result twice since a
  file last changed is not run and the model reads why; at the third such call the run
  stops and Pi says so ([the loop](../../tasks/20261005-215204-pi-local-loop/TASK.md)).
  A command gets two minutes unless the model asks for more.
- [`gpu-room.c`](gpu-room.c): asks the card for a model's memory in pieces and gives it back,
  before the download: WebGPU does not say how much is free. At most 6 GB, so a larger model can
  still find no room.
- [`SYSTEM.md`](SYSTEM.md), [`skills/`](skills/): for a session that starts on a local model,
  the guidance with the commands on `PATH` in place of Pi's Dolly guidance written for large
  models, and three short skills in place of the 14 KB `dolly` skill, which a 2B model seldom
  read ([measurements](../../tasks/20261023-160000-pi-local-smooth/TASK.md)). A bash result
  that says `command not found` adds what to use instead.
- [`prepare-local-llm.sh`](prepare-local-llm.sh) fetches sources and Dawn
  headers; [`prepare-local-llm-weights.mjs`](prepare-local-llm-weights.mjs)
  stages weights from their descriptions;
  [`test/local-llm-browser.mjs`](test/local-llm-browser.mjs) is an opt-in
  real-model check in Chrome and Firefox;
  [`test/measure-models.mjs`](test/measure-models.mjs) measures the models named
  on this machine's GPU (install, load, memory, tokens/s, a tool call, Pi's task).

## Limits

- Needs HTTPS or localhost and a WebGPU adapter; there is no CPU-only path.
- The table's Firefox speeds are of older versions, which settled each GPU wait on a 100 ms timer
  ([bug 1870699](https://bugzilla.mozilla.org/show_bug.cgi?id=1870699)). Firefox 162.0.1 is as fast as Chrome:
  Qwen3.5-2B wrote 21-24 tokens/s in it and 19-27 in Chrome, both on a computer busy with builds
  (26 December 2026).
- `gpu@0` gives what the device gives: weights, KV cache and scratch together
  fit the card or the engine ends with "out of GPU memory". Qwen3.5-4B Q8_0
  (4.48 GB, `qwen3.5-4b-q8`) loads at 16,384 tokens of context in 5.9 GB of an RTX
  5070's memory
  ([measurements](../../tasks/20261202-231820-limits/TASK.md)).
- Weight sizes are not total memory: each tab holds weights in WasmFS, the
  process and the GPU, and a model just unloaded can still hold GPU memory
  while the next one loads. Installed models are session files: a session
  holding one is larger than a save allows.
- A download comes from `huggingface.co`, which redirects to its CDN
  (`us.aws.cdn.hf.co` here); both send CORS headers. Many company proxies
  block them, and then `/local` says the host cannot be reached. A page whose
  HTTP policy has rules refuses that redirect ([network](../../docs/http.md)):
  there only the packaged models install.
- Qwen3.5 is a hybrid whose recurrent state cannot roll back: the engine
  keeps a checkpoint at each user message, so a new message re-evaluates the
  turn before it and tool turns evaluate only new tokens.
- The models are small: they complete short multi-step tasks and fail longer
  ones ([measurements](../../tasks/20261005-215557-local-models/TASK.md)). Image
  input is off.
