# Local models for Pi: Qwen at several sizes and quantizations, and other open-weight models

- STATUS: CLOSED
- PRIORITY: 280
- TAGS: local-llm,pi,gpu,upstreams,0.1.11

## Closed, 15 December 2026

Done: llama.cpp v1.1.1 (0105da468), `/local` downloads models from Hugging Face with a SHA-256 check
(72d3240a1) and resumes a broken download (6c1bbeff4); Gemma 4 12B, Qwen3.8-27B and Qwen3.5-9B Q8_0
are measured above, and the bound is the card's memory (about 9.6 GiB of GPU memory, a 15 GB file in
the kernel). Not done and not being worked on: f16 and Firefox figures for the large models, and why
Qwen3.8-27B generates 4 tokens a second. feature/local-models' four unmerged commits are older than
what was merged.

## Owner's decision (10 December 2026, 08:05)

Large models are not site packages: `/local` downloads them straight from their Hugging Face repo
(the `source` URL and SHA-256 in `models/*.json`), through the page's HTTP broker. One or two small
models (lfm3, qwen3.5-2b) stay site packages, for tests and offline use. The options weighed:
Cloudflare Pages (20,000 files: about 10,400 a version with the models), R2 (about $1 a month),
GitHub raw (40 GB of git history a version), GitHub Releases (no CORS header, measured), Hugging
Face (CORS and ranges, measured). The owner: "a lot of commercial company proxies block
huggingface so it's a bit annoying but I guess it's fine."

## State (10 December 2026, 13:20)

`feature/models-hf` (`work/models-hf`, main `9f0cacb92` on round 11a's images) implements the
owner's decision. Its images: llama-cpp, llama, pi, pi-dolly, pi-llm, pi-local and lfm3 rebuilt
there (llama.cpp v1.1.1); the rest are round 11a's. `17ffef013` stays on `feature/local-models`
for round 11b.

- **`/local` downloads a model without a package** (`model.mjs`'s `download`): Janis's `fetch`
  through http@0, the file written to `/usr/share/dolly/llm/ID.gguf.part` as it arrives with
  "Downloading ID from HOST: N of M MB" in Pi's status line every 0.5 s, then `sha256sum`
  (posix's): a wrong digest removes the file and names both digests; EIO before any byte says
  the host cannot be reached and that a proxy or firewall may block it; EIO after some says how
  far it came. Only then is the file renamed into place, so the kernel holds it once. The row in
  `/local` and its question name the host and the licence's file, which pi-llm now ships
  (`demos/local-llm/licenses/` to `/usr/lib/dolly-llm/licenses`).
- **The HTTP policy is unchanged.** pi-local declares no `HTTP` rows and the site's routes set no
  policy, so its page admits any HTTP(S) URL and follows a redirect the guest asks to follow
  (`page/http-policy.mjs`: `followRedirects: true` only without a policy; Janis's `fetch`
  defaults to "follow"); the site's CSP has `connect-src *`. `huggingface.co` answers 302 to
  `us.aws.cdn.hf.co`; both send `access-control-allow-origin` (`*` at the CDN, for the redirect's
  null origin), measured with curl and by the real installs below, whose only hosts were those
  two. An embedding whose policy has rules refuses that redirect (explicit rules refuse
  redirects), so there only the packaged models install: written in the README, no authority
  added, `docs/browser-boundary.md` untouched.
- **The catalog**: packages `qwen3.5-2b` (bundled in pi-local) and `lfm3` (local-llm-browser's
  second model). The recipes of `qwen3.5-4b`, `minicpm5-2b`, `qwen3.5-4b-q8`, `qwen3.5-9b`,
  `qwen3.5-9b-q8`, `qwen3.8-27b`, `gemma4-12b`, `ministral3-8b` and `lfm2.5` are gone, with their
  upstreams rows and the domain's list; the descriptions stay, without `packages`, but lfm2.5's.
  `docs/licences.md`: the downloaded weights are not redistributed (a row like Claude Code's).
- **LFM3 against LFM2.5** (`measure-models.mjs`, Chrome, f32, RTX 5070; `lfm/` in the evidence):

  | Model | File | Install (amy) | Load | GPU MiB | Kernel GB | Prompt tokens/s | Generated tokens/s | Pi's task |
  | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
  | `lfm3` | 1.10 GB | 26.0 s, 25.9 s | 1.4 s | 2,147, 2,170 | 2.86 | 734 (4,523) | 113, 111 | first attempt, twice (9 s) |
  | `lfm2.5` | 1.67 GB | 41.6 s | 2.0 s | 3,345 | 3.44 | 452 (4,522) | 110 | first attempt, once (14 s) |

  Equal on the task, so the smaller, faster one that can stop reasoning stays: `lfm3`.
- **Real Hugging Face through `/local`**, `minicpm5-2b` (1,561,318,368 bytes) in pi-local
  (`real-hf/`): Chrome 156 headless (software adapter) 280 s of download and 15 s of SHA-256;
  Firefox 159.0.1 in a window 197 s and 14 s. Kernel memory after, in both: 3.32 GB, of which
  files 3.20 GB (pi-local's 1.64 GB and the model's 1.56 GB): the file is held once.
- **The models still owed**, each downloaded from Hugging Face into pi-local's session by
  `measure.mjs` with `model.mjs`'s `download` (the `/local` code; nothing on this machine's disk),
  then measured by `measure-models.mjs`, Chrome 156 in a window on :148, f32, 16,384 tokens
  (`big/` in the evidence, the Wi-Fi's receive rate in `big/rx-rate.log`):

  | Model | File | Download | Load | GPU MiB (idle 268) | Kernel / engine GB | Prompt tokens/s | Generated tokens/s | Tool call | Pi's task |
  | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- | --- |
  | `gemma4-12b` | 6.98 GB | 961 s | 6.7 s | 9,674 | 8.74 / 2.61 | 98 (5,017) | 35 | malformed arguments | first attempt, 41 s |
  | `qwen3.8-27b` | 7.21 GB | 987 s | 6.3 s | 9,958 | 8.97 / 1.52 | 44 (5,316) | 4.0 | yes | first attempt, 150 s |
  | `qwen3.5-9b-q8` | 9.53 GB | 1,314 s | 8.8 s | 9,871 (idle 276) | 11.29 / 3.34 | 156 (5,316) | 43 | yes | first attempt, 36 s |

  - All three fit, at 9.4, 9.7 and 9.6 GiB (estimated 8.5, 9.4 and 9.5), now their
    descriptions' `gpu.f32`.
  - **The 9.53 GB file in the kernel**: 11,289,955,352 bytes of kernel memory after the download,
    of which files 11,168,946,903 (pi-local's image and the 9,527,502,048-byte model): the file
    once. As a package built before `17ffef013` it needed two copies (about 19.2 GB, over the
    16 GiB a kernel has); downloaded, nothing doubles it, and the 9.6 GiB of GPU memory binds
    first on this card. A tab could hold a GGUF of about 15 GB beside pi-local's image (16 GiB
    less the 128 MiB reserve, the image's 1.64 GB and 0.12 GB of the kernel's own).
  - Gemma 4's required tool call (`tool_choice: required`, `measure.mjs`) came out as one bash
    call whose arguments repeat `end_command` keys: llama.cpp's Gemma 4 grammar with a forced
    call. Pi's own loop, which never forces one, ran the task.
  - Qwen3.8-27B in 2 bits answers usefully (the count, the tool call, the task), at 4 tokens/s
    against Qwen3.5-9B Q4_K_M's 48: three times the parameters, twelve times slower. Why is not
    measured; its IQ2_XXS and IQ1_S kernels on the f32 path are where to look.
  - The first try of `gemma4-12b` (09:15-09:30, before `ea4314519`) ended with EIO after about
    14 minutes; the second, the same file over the same Wi-Fi, completed. `ea4314519` makes such
    a break say how far it came; `feature/local-resume` resumes it (below).

**A broken download resumes** (`feature/local-resume`, 10 December 2026, 15:13; evidence in
`work/evidence-2026-12-10/local-resume/`, round 11a's images with this branch's llama-cpp,
llama, janis, pi, pi-dolly, pi-llm and pi-local):

- A break (EIO) keeps `ID.gguf.part`. `download` asks for the rest with `Range: bytes=N-` and
  appends only a 206 whose `content-range` is `bytes N-(size-1)/size`; a 200 starts the file
  over; any other answer is reported and the file removed. A break is retried three times, 2, 4
  and 6 s apart, the status line saying how far it came; then the error says so, and choosing
  the model again continues it. The SHA-256 check and the rename are unchanged.
- No authority added: `range` is one of the ordinary request headers the page's broker forwards
  (`page/http-policy.mjs`), and Hugging Face's CDN exposes `content-range`
  (`access-control-expose-headers: *`, curl).
- `local-source-browser.mjs` breaks the good fixture's first response after 16 MiB of its 32
  and answers ranges with 206. `/local` installs it with exactly two responses, the second from
  the file's end for exactly the rest, and the digest checks out: 10 of 10 in Chrome 156
  headless (36-42 s) and 10 of 10 in the installed Firefox 159.0.1 in a window on :151
  (38-74 s), each alone, 14:53-15:11. A copy that logs the responses showed the second from
  byte 16,777,216 in both browsers (`served-*.log`).
- The test now clears the screen before its second Pi. The first Pi's hint stayed visible, so
  under load (13-15) `/local` was typed while the new Pi was still starting, and Pi puts a
  command back then ("Startup is still in progress"): 4 of 4 Chrome runs failed so before the
  fix (`stale-hint/`), 0 of 20 after.
- `local-llm-browser.mjs` once in each browser on :151: the start screen, the bundled model's
  inference, reuse, cancellation, session restore, fresh boot and Pi's first task passed in
  both. Both runs were stopped at the second model: `lfm3`'s package is not in round 11a's
  images and was not built here (the lane's builds were kept to pi-local's closure), so `/local`
  could not install it. Its install goes through `amy`, not `download`.

Tests (`work/evidence-2026-12-10/local-models-hf/`, each run alone):
- `local-source-browser.mjs` (new): a fixture stands in for Hugging Face, `/repo/resolve/pin/model.gguf`
  answering 302 to another host (`localhost` for `127.0.0.1`), both with
  `access-control-allow-origin: *`, 32 MiB sent 256 KiB every 50 ms. In pi-local's Pi, `/local`
  installs it (the count rises through at least three values to the total, the file then has
  its size), refuses a description with a wrong digest (the digest received is named, no file
  stays) and names a host where nothing listens; no `.part` stays. On the final image, 10 of 10
  in Chrome 156 headless (its software adapter; 30-32 s each) and 10 of 10 in the installed
  Firefox 159.0.1 in a window on :148 (32-42 s; headless Firefox has no adapter, and the
  installed one's only with `gfx.webgpu.ignore-blocklist`, `probe-ff.mjs`), so demoTest's
  `webgpu: "window"` now opens the installed Firefox in a window. Before the last image (only
  the GPU figures differ) 10 of 10 again in each (`src-ten-chrome`, `src-ten-firefox`).
- `local-llm-browser.mjs` (second model `lfm3`, installed and chosen with `/local`, then Pi's
  file task on it): on the final image 10 of 10 in Chrome 156 (166-191 s) and 10 of 10 in the
  installed Firefox 159.0.1 (218-234 s), on :148 under the GPU lock, 11:39-13:18 (`llm-ten/`).
- `amy-browser.mjs` (local-llm's cases, pi-llm with its licences): passed once in each browser.
- `models.test.mjs` 10 of 10; `demos/packages.test.mjs` (main fails it since the
  local-models merge: seven packages no test names; here only `qwen3.5-2b`, which pi-local
  builds with, and `lfm3`, which local-llm-browser installs, remain), `test/upstreams.test.mjs`,
  `test/platform-documents.test.mjs`, `test/dollyfile-graph.test.mjs` passed, also on this
  branch merged with main `a6a52e829` (a clean merge, tried in a scratch worktree).

Left:
- f16 (Chrome with `vulkan_enable_f16_on_nvidia`) and Firefox for the new models: not measured.
- Why Qwen3.8-27B generates 4 tokens/s.
- A real break resumed from Hugging Face: not seen yet. The fixture and the range probe
  (`range-probe.mjs`: 206 with its `content-range` after the redirect) stand for it.
- Round 11b builds these images with `17ffef013`; the series above ran on round 11a's images
  with this branch's rebuilds.

## Order

1. llama.cpp to its latest release (task upstream-updates' row), the existing models and tests
   passing on it.
2. The largest model that loads and answers usefully, measured: Chrome's memory64 caps a Wasm
   memory at 16 GiB, gpu@0's buffer limits were raised (task no-arbitrary-limits); what bounds a
   model now (weights on the GPU, KV cache, the tab) is measured, not assumed.
3. Qwen at several sizes and quantizations within that bound, and other open-weight models (the
   current open releases with GGUFs and licences that allow redistribution: Gemma, Llama, Mistral,
   Phi, DeepSeek distills, gpt-oss, ...), each a package Pi lists, chosen by what each adds.

## Done when

- llama.cpp at its latest release, the existing models' tests passing.
- Each new model listed by `/local`, which downloads it from its Hugging Face source (the small
  ones are packages, `amy install NAME`), its load time, memory, tokens per second on uber's GPU
  and a tool-using answer in Pi measured and recorded here.
- The largest size that works and what stops the next one recorded here.

## Measured (10 December 2026, 05:43-05:51)

`demos/local-llm/test/measure-models.mjs` on `feature/local-models-build` (round 11a's images,
llama.cpp v1.1.1, `0de7b5acc` and `09377dc6a` below), Chrome on the RTX 5070 (12,227 MiB) on
display :148 under the GPU lock, f32 shaders (driver 580.196.07), 16,384 tokens of context,
thinking off. `lfm3` installed with `amy` from its package; the others brought with `curl` from
the test server (their packages are not built). Logs and rows in `work/models-build/build/models/`
and `build/llm-proof/models.jsonl`.

| Model | File | Install | Load | GPU MiB (idle 320) | Kernel / engine GiB | Prompt tokens/s | Generated tokens/s | Tool call | Pi's task |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- | --- |
| `lfm3` | 1.10 GB | 25.7 s (amy) | 1.3 s | 2,153 | 2.66 / 0.68 | 725 (4,523) | 122 | yes | first attempt, 9 s |
| `qwen3.5-4b-q8` | 4.48 GB | 29.8 s (curl) | 4.1 s | 6,082 | 5.82 / 1.98 | 289 (5,316) | 58 | yes | first attempt, 20 s |
| `qwen3.5-9b` | 5.68 GB | 37.6 s (curl) | 4.6 s | 6,691 | 6.93 / 2.18 | 172 (5,316) | 48 | yes | first attempt, 31 s |
| `ministral3-8b` | 5.20 GB | 35.4 s (curl) | 4.2 s | 10,262 | 6.48 / 1.17 | 149 (5,539) | 47 | yes | first attempt, 28 s |

- All four fit. The largest, Ministral 3 8B, leaves about 1.6 GiB of the card: its f32 KV
  cache is 4,352 MiB and the attention scratch 1,100 MiB (llama.cpp's log), as estimated.
- The estimates held within 2%: 2.0, 5.84, 6.42 and 9.93 GiB estimated; 2.10, 5.94, 6.53 and
  10.02 measured. So Gemma 4 12B (8.55 GiB), Qwen3.8-27B in 2 bits (9.43) and Qwen3.5-9B Q8_0
  (9.54) should fit the same card; not measured.
- The kernel holds pi-local with its bundled 2B (about 1.6 GiB) and the model; the engine
  holds the CPU-side input embedding and its buffers. Neither is near 16 GiB.
- The descriptions' `gpu.f32` now hold these figures; `gpu.f16` are still estimates.
- gpu@0's dispatch cap (2^20 workgroups) does not bind: Ministral ran with it removed and
  again with it in place, the same (`build/models/measure-cap.log`); `worker.mjs` is unchanged.

What llama.cpp v1.1.1 needed on round 11a's images:
- `0de7b5acc`: it reads ranges back from the GPU larger than gpu@0 maps at once (16 MiB,
  "Mapping limit", opcode 10 in the GPU Worker), so the bundled 2B's first request ended "Dolly
  WebGPU: Argument list too long" in both browsers; `webgpu.cpp` now maps a window at a time.
- `09377dc6a`: Pi 1.8.0's `pi.exec` needs `buffer.constants.MAX_STRING_LENGTH`, which Janis
  lacked, so `/local` could install no model ("maxBuffer must be an integer between 0 and
  undefined bytes"); Janis now gives QuickJS-ng's limits.

Tests (each alone, display :148 under the GPU lock for the GPU test):
- `local-llm-browser.mjs`: 10 of 10 in Chrome (175-212 s each) and 10 of 10 in Firefox (240-616 s;
  the last three slower while the machine was busy), 05:35-07:08 (`build/models/series.log`,
  each run's log `build/models/local-llm-BROWSER-N.log`).
- `amy-browser.mjs` (headless): 10 of 10 in Chrome and 10 of 10 in Firefox (12-13 s each);
  `models.test.mjs` passed.

Disk the rest needs: each package holds its GGUF three times while it builds (`.cache`, the
snapshot, its pack), twice after the download is removed, and its build holds it twice in
kernel memory until `17ffef013` is in a round. The six packages not built are 39.1 GB of GGUF:
117 GB on disk with their downloads kept, 78 GB with them removed. A full round that builds all
seven new packages stages 40.2 GB of downloads and writes about 80 GB of snapshots and packs.

## How a model runs now (main `766a0a1ad`)

- A model package is one GGUF, its description `models/ID.json` and its licence (`FROM
  /Dollyfile-system`, three `SOURCE` rows). Staging (`prepare-local-llm-weights.mjs`) fetches
  the description's `source.url` with `fetch-verified-file.sh` into `.cache/ID-SHA256.gguf`
  and hard-links it into `dist/static/llm/ID/`. `pi-llm` holds every description (from
  `provider.tar`), so `/local` lists a model before it is installed; `pi-local` bundles
  `qwen3.5-2b`.
- `amy install ID`: packages@0 fetches the package's packs, published as 20 MiB parts and each
  checked as it streams; the OPFS pack store keeps verified packs. The kernel writes the GGUF into
  its filesystem, 1 MiB blocks in its own Wasm memory (3.05 GB of kernel for the 3.01 GB 4B).
- Pi's provider (`local-model-provider.js`) gives Pi's `openai-completions` adapter a `fetch`
  bound to `client.mjs`, which spawns `dolly-llama MODEL.gguf 16384` (Pi's `contextWindow`) and
  writes llama-server request lines to it.
- `dolly-llama` (`main.cpp`): every layer on the GPU, one CPU thread, batches of 512, no mmap, no
  warmup. With `shader-f16`, llama's WGSL, an f16 KV cache and flash attention on auto. Without
  it, as in Chrome on uber (NVIDIA driver 580.196.07, before 615.71), `webgpu.cpp` widens f16 to
  f32, the KV cache is f32 and flash attention is off. Template, tool-call grammar and parser,
  stops and sampling defaults come from the GGUF. Turns reuse the evaluated prefix, and a hybrid
  keeps two recurrent checkpoints (50 MiB each for the 4B).
- Weights to the GPU: llama.cpp's loader reads the GGUF from the kernel's filesystem into the
  engine's own memory. The input layer (token embeddings) stays there, on the CPU; a tied output
  layer is copied to the GPU. Every other tensor goes through a read buffer of its size,
  `ggml_backend_tensor_set`, `wgpuQueueWriteBuffer`, and `webgpu.cpp`'s `WRITE_BUFFER` packets
  (at most 1 MiB, through the gpu@0 mailbox) to `host/gpu/worker.mjs`. The worker writes them
  into GPUBuffers of up to the device's `maxBufferSize`: 4 GiB - 4 in Chrome, 2 GiB - 4 in
  Firefox. The 4.48 GB Q8_0 was ready in 8 s (0.56 GB/s); `curl` brought it into a session in
  49 s, and `amy install` brought the 3.01 GB package in 80 s (Chrome) and 91 s (Firefox).

## What bounds a model

The order in which the bounds bind on uber (RTX 5070, 12,227 MiB, 569 MiB used by the desktop
tonight, so about 11.4 GiB free):

1. **GPU memory.** gpu@0 counts buffers and lets the device refuse; the engine ends with "out of
   GPU memory". What a model needs:
   - its weights, less the input embedding, plus a tied output's copy;
   - the KV cache: f32 on uber's Chrome, f16 with `shader-f16`;
   - without flash attention, the attention scratch: heads × context × 512 × 4 bytes, 582 MiB
     for the 4B's 16 heads at 16,384 (`work/limits-scratch/model/chromium-new-q8-answer.log`);
   - the recurrent state.

   The estimate gives 5.84 GiB for Qwen3.5-4B Q8_0; measured, 5,942 MiB.
2. **The build's copy of a `SOURCE` file.** `fetch_source` wrote `DEST.dolly-part`, then copied it
   to `DEST`, so a capture held the file twice. Round logs: the 4B at 5,913 MiB of kernel
   memory for a 2,870 MiB file, `minicpm5-2b` at 3,144 MiB for 1,489. pi-local (which `INSTALL`s
   the 2B) captured at 1,598. So a package's file could not exceed about 8.4 GB; `17ffef013`
   removes the copy. A build's PSS is its kernel memory plus about 0.5 GB (6,393 MiB for the
   4B), and the round budgets 9 GiB a job: build model packages over 4 GB with
   `DOLLY_IMAGE_JOBS=1`.
3. **The kernel's memory is the filesystem**: 16 GiB, the bound of Chrome, Firefox and
   `wasm-ld`, less a 128 MiB reserve and the session's own image (pi-local 1.7 GB with its
   bundled 2B). A GGUF over about 15 GB cannot be in a tab at all, on any GPU.
4. **The engine's memory**, also 16 GiB, holds the CPU-side tensors (0.15 to 1.1 GB for the
   candidates' input embeddings), a read buffer of the largest GPU tensor (about 1 GB at most)
   and checkpoints: 1.54 GiB for the 4B Q4_K_M, 2.12 for Q8_0. Never first.
5. **Chrome's sandbox** commits under 32 GiB of grown memories to a page (task
   no-arbitrary-limits); the tests run without it. The kernel (image and model), the engine
   (2-3 GiB) and Pi (16 GiB from its start if its runtime is a threaded program) together could
   refuse a model of about 11 GB in a user's Chrome while the tests pass. Not measured.
6. **A binding's size**, 2 GiB - 4 in both browsers: without flash attention the scratch is one
   tensor of heads × 32 MiB at 16,384 tokens. gpt-oss-20b's 64 heads make exactly 2 GiB, which
   is refused; 48 heads or fewer fit. gpu@0 also caps a dispatch at 2^20 workgroups
   (`worker.mjs`, "Dispatch limit", `E2BIG`) and a mapping at 16 MiB. The limits task's
   inventory missed both; neither should bind for these shapes, and `engine.log` names them if
   they do.
7. **Distribution and disk.** The site holds a model twice in each version: its `dist/static/llm`
   parts, for a rebuild, and its package's packs (147 and 142 files for the 4B in v0.1.10).
   Parts are 20 MiB, and Pages allows 20,000 files a deployment over all kept versions. v0.1.10
   is 6,558 files and 26 GB, and v0.1.7 was retired for that limit. The seven new models (40.2
   GB) add about 3,850 files and 80 GB a version. On uber, each model also takes about three
   times its size on disk (`.cache`, its package in `dist`, the release); 93 GB were free
   tonight.

### 7B, 14B and 32B at Q4 and Q8 on uber (16,384 tokens, Chrome's f32 path)

| Size | Q4 (about 4.5 bits a weight) | Q8 (8.5 bits) |
| --- | --- | --- |
| 7-9B | Fits; nothing binds. 6.4 GiB for Qwen3.5-9B (8 attention layers of 32), 9.9 GiB for Ministral 3 8B (full attention: 4.2 GiB of f32 KV cache) | The build's copy first (9.53 GB file); then it fits at 9.5 GiB for the hybrid 9B. A full-attention 8B at Q8 (about 13 GiB) is the GPU's |
| 14B | The build's copy at the edge (8.2-9.1 GB files); at runtime the GPU for dense full attention (Ministral 3 14B: 13.4 GiB f32, 10.1 with f16 and flash attention). MiniCPM5-15B-A2.5B (MoE): 10.3 GiB, at the edge | The GPU (the weights alone are about 13 GiB), and the file (14.4 GB) nearly fills the kernel |
| 27-32B | The kernel: Q4 files of 16-20 GB do not fit a tab beside pi-local's image. Only 2 bits fit: Qwen3.8-27B UD-IQ2_XXS, 7.21 GB, 9.4 GiB | The kernel (29-35 GB) |

**The largest expected to work on uber:** Qwen3.8-27B in 2 bits by parameters (9.4 GiB
estimated, of about 11.4 free), and Qwen3.5-9B Q8_0 by bytes (9.53 GB file, 9.5 GiB; its
package needs `17ffef013`). The next ones and what should stop them:

- MiniCPM5-15B-A2.5B Q4_K_M: the build's copy (9.12 GB file), then the GPU's last GiB.
- gpt-oss-20b: the GPU in every mode (13.6 GiB on the f32 path, 11.3 with f16 and flash
  attention), and without flash attention its 2 GiB binding.

On a card of 16 GB or more, the kernel's 16 GiB is the end: about 15 GB of GGUF. Examples
are gpt-oss-20b (12.1 GB) and Qwen3.8-27B UD-IQ3_S (12.0 GB).

Estimates: a scratch script (not kept). Its inputs: each GGUF's header,
read with HTTP range requests (no weights fetched); the input embedding's size from its tensor
type; KV per token from the attention layers, KV heads and key and value lengths (sliding-window
layers at window + 512 cells); the scratch as heads × 32 MiB + 70 MiB; 0.05 GB other.

## Candidates (Hugging Face API, 9 December 2026)

The newest Qwen generations, Qwen3.6 (April), Qwen3.8 (August) and Qwen4 (35B-A3B, 3
December), have no size between 4B and 27B: Qwen3.5 (February) is the newest with 0.8B to 9B.
Qwen3.8-27B uses Qwen3.5's `qwen35` architecture.

Chosen (each the exact file; the SHA-256 is the Hub's LFS oid; trained context; GPU estimate
for the f32 path at 16,384 tokens):

| Package | Model, quant | Bytes | Context | Tools, thinking | Licence | llama.cpp | GPU est. f32 / f16 |
| --- | --- | ---: | ---: | --- | --- | --- | --- |
| `qwen3.5-4b-q8` | Qwen3.5-4B Q8_0 (unsloth) | 4,482,403,488 | 262,144 | `<tool_call>`, switch | Apache-2.0 | both | 5.9 measured / 5.0 |
| `qwen3.5-9b` | Qwen3.5-9B Q4_K_M (unsloth) | 5,680,522,464 | 262,144 | `<tool_call>`, switch | Apache-2.0 | both | 6.4 / 5.5 |
| `qwen3.5-9b-q8` | Qwen3.5-9B Q8_0 (unsloth) | 9,527,502,048 | 262,144 | `<tool_call>`, switch | Apache-2.0 | both | 9.5 / 8.7 |
| `qwen3.8-27b` | Qwen3.8-27B UD-IQ2_XXS (unsloth) | 7,206,043,648 | 262,144 | `<tool_call>`, switch | Apache-2.0 | both | 9.4 / 7.8 |
| `gemma4-12b` | Gemma 4 12B-it QAT Q4_0 (Google) | 6,975,879,296 | 262,144 | Gemma 4's (PEG_GEMMA4), switch | Apache-2.0 | both | 8.5 / 7.5 |
| `ministral3-8b` | Ministral 3 8B Instruct 2512 Q4_K_M (Mistral AI) | 5,198,911,904 | 262,144 | `[TOOL_CALLS]`, none | Apache-2.0 | both | 9.9 / 6.9 |
| `lfm3` | LFM3-1.7B Q4_K_M (Liquid AI) | 1,099,627,808 | 262,144 | `<tool_call>`, switch | LFM Open License v1.0 | v1.1.1 | 2.0 / 1.5 |

URLs and SHA-256 (`https://huggingface.co/REPO/resolve/REVISION/FILE`, also in `models/ID.json`):

- `unsloth/Qwen3.5-4B-GGUF` `e87f176479d0855a907a41277aca2f8ee7a09523` `Qwen3.5-4B-Q8_0.gguf`
  `10cc391b403021dd11c614679d2fd92f611c3681d29e29651b717316965d61e1`. The file of task
  no-arbitrary-limits.
- `unsloth/Qwen3.5-9B-GGUF` `3885219b6810b007914f3a7950a8d1b469d598a5`:
  - `Qwen3.5-9B-Q4_K_M.gguf` `03b74727a860a56338e042c4420bb3f04b2fec5734175f4cb9fa853daf52b7e8`;
  - `Qwen3.5-9B-Q8_0.gguf` `809626574d0cb43d4becfa56169980da2bb448f2299270f7be443cb89d0a6ae4`.
- `unsloth/Qwen3.8-27B-GGUF` `4af51b3542f775b0a8e4b310bfb3f17e01c306c9`
  `Qwen3.8-27B-UD-IQ2_XXS.gguf` `f51f7340110329e897623338c9458544a88a76bfbc360808c847b8d8d0277a6c`
- `google/gemma-4-12B-it-qat-q4_0-gguf` `29d097773436b69ff9feafd636ab4cf873786537`
  `gemma-4-12b-it-qat-q4_0.gguf` `93567e57a8fe10b23569b9d9ec38cd005deedf71e29477c421a4b83f418a538b`
- `mistralai/Ministral-3-8B-Instruct-2512-GGUF` `0102285ad796bd99af90f58de616092e5630e970`
  `Ministral-3-8B-Instruct-2512-Q4_K_M.gguf` `33e7a72cf5e6e2cfc2f2847075acc013d68bba023e35310cef86b5cf8fdca761`
- `LiquidAI/LFM3-1.7B-GGUF` `cd0c74c575b5c416f3011b5b4c298077f26ca8c2` `LFM3-1.7B-Q4_K_M.gguf`
  `3793e1e6e2266919d6e015287221b41100175a98eddaba92e111aed3b05c93c4`

Why each:

- **Qwen**: four sizes (2B, 4B, 9B, 27B) and three widths (2, 4.5 and 8.5 bits):
  - the 4B and the 9B in Q4_K_M and Q8_0, so what 8 bits buy can be compared at two sizes;
  - the 27B in 2 bits, the largest Qwen that should fit 12 GiB. unsloth's UD-IQ2_XXS keeps 109
    tensors at IQ1_S, so whether it answers usefully is the measurement's question.

  unsloth's 9B has no MTP layer; bartowski's Q4_K_M has one, which llama.cpp loads and does not
  use, and is 0.5 GB larger.
- **Gemma 4 12B**: a second family at the largest dense size that fits, in Google's own QAT
  Q4_0, with sliding-window attention on 40 of 48 layers. Native tool calls (llama.cpp has a
  parser for them) and a thinking switch.
- **Ministral 3 8B**: the only dense full-attention model. Mistral's tool format, no thinking (direct
  answers), and the model that measures the f32 KV cache's cost.
- **LFM3-1.7B**: the smallest download, for an integrated GPU. It switches thinking, which LFM2.5
  cannot. If it does better than `lfm2.5`, it replaces it.

Licences, checked in their text:

- Qwen3.5-9B's and Qwen3.8-27B's `LICENSE` is the same Git blob as `Qwen-LICENSE`
  (`f938136e`, Apache 2.0).
- Google's Gemma 4 licence page is the Apache License 2.0 text, with no other terms on it.
- Mistral's card links apache.org's `LICENSE-2.0.txt`, which is now `Apache-2.0-LICENSE`
  (`cfc7749b`).
- LFM3's `LICENSE` is LFM Open License v1.0, the same text as `LFM-LICENSE` (a trailing space and
  the final newline differ). The owner accepted that licence for `lfm2.5` on 2026-10-23.

Not packaged now:

- **MiniCPM5-15B-A2.5B** (OpenBMB, 18 November; MoE with 2.5B active, so fast): Q4_K_M
  9,115,883,936 bytes, `658e7b698a9ad0a7bd061b9a676a48c5c6acc0cf8bb98e327d6b3c8b306cf523` at
  `openbmb/MiniCPM5-15B-A2.5B-GGUF` `9f0e57b2c67d789c4d746ea10090653fa37886c9`; Apache-2.0
  (its card). It needs v1.1.1 (`minicpm5_moe`), `17ffef013` for its package, and 10.3 GiB
  (9.5 with flash attention). The next one to try after the 9B Q8_0.
- **gpt-oss-20b** (OpenAI, August 2025): MXFP4 12,109,566,624 bytes,
  `27cd6c432c7672cb812a92f611cf3ba7bbc35928262bb1e1253ff4ee6ae35901` at
  `ggml-org/gpt-oss-20b-GGUF` `41e8a94d15d62070b36cf4553a0250717ecf46b8`. Apache-2.0, plus a
  one-sentence usage policy (comply with applicable law). 13.6 GiB on the f32 path, and 11.3
  even with f16 and flash attention, the whole free card: the model to curl into a session to
  record what stops it.

Rejected:

- **Llama.** Meta's newest small models are Llama 3.2 3B and 3.1 8B (2024), and Llama 4 starts at
  109B. Their community licence adds attribution, an acceptable-use policy and a user-count
  clause. Full attention (4 GiB of f32 KV at 16,384 for the 8B).
- **Phi.** The newest is Phi-4-mini (February 2025), and the Hub has no Phi-5. Qwen3.5-4B fills
  the same memory, and is newer.
- **DeepSeek distills.** The newest small one is DeepSeek-R1-0528-Qwen3-8B (May 2025), a reasoning
  model on Qwen3-8B with full attention. Qwen3.5-9B supersedes it.
- **Granite 4.2 8B and 3B** (IBM, August, Apache-2.0): dense, full attention with 8 KV heads
  (10.9 GiB for the 8B), and nothing over Qwen at their sizes.
- **Ministral 3 14B**: 13.4 GiB on the f32 path.
- **Gemma 4 E4B, and NVIDIA's Nemotron-3.5-Bolt-E4B built on it** (OpenMDW-1.1, not read): about
  4B of compute, which the Qwen 4B packages cover.
- **Gemma 4 26B-A4B and 31B, Qwen3.6/3.8-27B at Q4, Qwen4-35B-A3B**: files of 15 GB and more, which
  do not fit the kernel beside Pi's image.

## Measurement after the round

Preconditions: round 11a's images. Then the measurement build: `c4c8f92bc` (llama.cpp v1.1.1)
and this branch **without `17ffef013`**, which would rebuild everything; repin with
`update-recipe-pins --sources`; build `llama-cpp`, `llama`, `pi-llm` and `pi-local`, then the
model packages one at a time (`DOLLY_IMAGE_JOBS=1`, disk checked between them, `work/disk.sh`
after). `qwen3.5-9b-q8` is measured by `curl` until a round has `17ffef013`. About 40 GB of
downloads.

Per model, in Chrome on the RTX 5070, on a private Xvfb display under the GPU lock, with nothing
else on the GPU:

1. Install: `amy install ID` in pi-local from the test site. Record the seconds and the kernel
   memory after (`/proc/memory`).
2. Load: `dolly-llama /usr/share/dolly/llm/ID.gguf 16384` to its ready event. Record:
   - the seconds;
   - GPU MiB, as `nvidia-smi`'s peak for the browser's processes less idle, sampled every
     0.5 s;
   - the engine's memory;
   - the log's KV and compute buffer sizes.
3. Speed: a 3,600-token prompt and 384 generated tokens, then a turn that reuses the prompt;
   prompt and generated tokens/s from the engine's timings.
4. Tools: `fixtures/local-llm.mjs`'s checks (an answer, a required bash call, the result
   reaching the model, reuse, a refused field, cancel). Then in Pi, `pi --mode json -p TASK`
   with `fixtures/agent-proof.mjs` (list, write `hello.c`, compile, run, report): three
   attempts, thinking off. The models that pass then take the four longer tasks of
   `20261023-160001-local-models`.
5. Both shader kinds: Chrome as it is (f32 on this driver) and with
   `--enable-dawn-features=vulkan_enable_f16_on_nvidia`, so `gpu.f32` and `gpu.f16` are
   measured.
6. Flash attention on the f32 path: v1.1.1's `flash_attn_ext` takes f32 K and V
   (`ggml-webgpu.cpp`, `supports_op`), but `main.cpp` turns it off without `shader-f16`. Run
   `ministral3-8b`, `gemma4-12b` and `qwen3.8-27b` with it on, and record GPU MiB, tokens/s and
   the same answers. If it holds, `main.cpp` loses that one clause, and the f32 figures drop by
   the scratch (0.6 to 1.1 GiB).
7. The edge, with no package (as `work/limits-scratch/model/run.mjs` did, by `curl` into a
   session): gpt-oss-20b and MiniCPM5-15B-A2.5B. Record what stops each.
8. Once each: Firefox with the largest that passes in Chrome (its buffers are 2 GiB, and its
   4B Q8_0 used 8.6 GiB), and Chrome with its sandbox, with that model and Pi, for the 32 GiB
   of grown memories.

Record here a row per model:

- package and bytes;
- install s and load s;
- GPU GiB, f32 and f16;
- kernel GiB and engine GiB;
- prompt and generated tokens/s;
- the proof, and the agent task's attempts.

Then write the measured GPU figures into each `models/ID.json` and the README's table. Keep the
models that answer usefully, and remove the others' recipes, rows and descriptions.

Tests:

- New, opt-in like the model steps of `local-llm-browser.mjs` (DISPLAY and a hardware GPU,
  not in the suite): `demos/local-llm/test/models-browser.mjs`. `DOLLY_LLM_MODELS` (default:
  every description) chooses the models; for each, a fresh pi-local page runs steps 1-4 with
  `nvidia-smi` sampled from Node, and writes `build/llm-proof/models.json`, so a later
  llama.cpp update reruns the table.
- `fixtures/local-llm.mjs`: record the load time (spawn to the ready event) in
  `local-llm-proof.json` beside the timings it already keeps.
- `local-llm-browser.mjs`: its second model is `lfm3` since the owner's decision (10 December),
  the only other package.
- `models.test.mjs`: a description without `packages` is one file with a SHA-256.

## Not settled

- Whether Qwen3.8-27B in 2 bits answers usefully.
- The sandboxed page's 32 GiB of grown memories with Pi and a 9-10 GB model.
- `17ffef013` passes the `dollyfile-cases` browser suite in a full round (no package is over
  8.4 GB any more: the largest is pi-local's bundled 1.4 GB).
