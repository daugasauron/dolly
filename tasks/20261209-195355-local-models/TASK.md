# Local models for Pi: Qwen at several sizes and quantizations, and other open-weight models

- STATUS: OPEN
- PRIORITY: 280
- TAGS: local-llm,pi,gpu,upstreams,0.1.11

## State (9 December 2026)

Open. The owner, 9 December: "I want to add a few different local models as pi extensions, qwen
with different param count and quant (larger models should be possible now with GPU limit
removed), but also other open weight models. This ties back into the upgrade thing as well, I'm
sure llama is quite outdated by now so that should be upgraded first."

Now (demos/local-llm): llama.cpp and ggml at commit 093a2f86c3e3 (upstream v1.1.1, 4 December),
run on gpu@0 by Pi's local-model provider (`local-model-provider.js`, packages pi-llm and
pi-local); models qwen3.5-2b, qwen3.5-4b, minicpm5-2b, lfm2.5 (2.6B), each a package of one GGUF.

Order:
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
- Each new model a package (`amy install NAME`), Pi's provider listing it, its load time, memory,
  tokens per second on uber's GPU and a tool-using answer in Pi measured and recorded here.
- The largest size that works and what stops the next one recorded here.
