import assert from "node:assert/strict";
import { browserTest, runSteps } from "./browser.mjs";
import socketCases from "./cases/sockets.json" with { type: "json" };

// Local stream sockets between processes (test/cases/sockets.json), the
// runtime's and the libc's, in `system`, which declares nothing for them.
await browserTest("sockets", { image: "system", browsers: ["chromium"] }, async ({ open }) => {
  const { page, submit } = await open();
  await runSteps(submit, socketCases);

  // Sockets add no kernel import: http@0's dispatch stays the one network edge.
  assert.deepEqual(await page.evaluate(async () => WebAssembly.Module.imports(
    await WebAssembly.compileStreaming(fetch("/dist/dolly.wasm"))).map(entry => `${entry.module}.${entry.name}`).sort()),
  ["env.dolly_audio_dispatch", "env.dolly_bootstrap_write_bytes", "env.dolly_build_input_read", "env.dolly_clock_monotonic",
    "env.dolly_clock_realtime", "env.dolly_download_dispatch", "env.dolly_entropy", "env.dolly_gpu_dispatch", "env.dolly_html_dispatch",
    "env.dolly_http_dispatch",
    "env.dolly_memory_grow", "env.dolly_microphone_dispatch", "env.dolly_nena_dispatch", "env.memory"]);
});
