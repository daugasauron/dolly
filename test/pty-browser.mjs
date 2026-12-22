import assert from "node:assert/strict";
import { browserTest, runSteps } from "./browser.mjs";
import pty from "./cases/pty.json" with { type: "json" };

// Pseudo-terminals (test/cases/pty.json), the runtime's and the libc's, with a
// program compiled in `system`, which declares nothing for them.
await browserTest("pty", { image: "system", browsers: ["chromium"] }, async ({ open }) => {
  const { page, submit } = await open();
  await runSteps(submit, pty);

  // A pseudo-terminal adds no kernel import: nothing of it leaves Wasm.
  assert.equal(await page.evaluate(async () => WebAssembly.Module.imports(
    await WebAssembly.compileStreaming(fetch("/dist/dolly.wasm"))).some(entry => /pty/.test(entry.name))), false);
});
