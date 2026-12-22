// Upstream's DeviceContext on WebGPU, in Chrome and the installed Firefox on a hardware adapter: the
// kernels of demos/mojo/target/test/fixtures, built in a default session with max installed and gpu@0
// enabled (over pointers, shared memory and layout's TileTensors, and what they print), a hello of
// upstream's own as written, and frames shown with enqueue_present. The compiler itself:
// mojo-build-browser.mjs.
// Usage: DISPLAY=:N [DOLLY_BROWSER=firefox] node demos/mojo/test/mojo-browser.mjs
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { demoTest, writeCommand } from "../../browser.mjs";
import { sourcePins } from "../../../scripts/upstreams.mjs";

const root = new URL("../../../", import.meta.url);
const notebooks = `.cache/modular-${(await sourcePins(root.pathname)).get("MODULAR").commit}/Mojo/docs/site/code/tools/notebooks`;
// Each program, and the check of what it prints.
const programs = {
  kernels: "./kernels | grep -qx 'MOJO-KERNELS wrong: 0 0 0 0 4898230'",
  shared: "./shared | grep -qx 'MOJO-SHARED wrong: 0 of 8 fewest marks 256'",
  tiles: "./tiles | grep -qx 'MOJO-TILES 3072.0 wrong: 0 29056'",
  // Each thread's line, the message of the assertion that ends thread 2, and what the others then stored.
  output: "./output > output.txt && grep -qx 'thread 1 of 3 holds 1.25' output.txt" +
    " && grep -q 'Assert Error: thread 2 stops here$' output.txt && grep -qx 'MOJO-OUTPUT \\[-1.0, -1.0, 2.25\\]' output.txt",
  gpu_hello: "./gpu_hello | grep -qx 'Hello from the GPU'",
  present: "./present | grep -qx 'MOJO-PRESENT 60 0xff0014f6'",
};

for (const browser of browsers) await demoTest("mojo on WebGPU", { image: "default", webgpu: "window", browser, timeout: 600_000 }, async ({ open }) => {
  const { page, run } = await open();
  await run("nena enable gpu && amy install max > /tmp/amy.log 2>&1 && mkdir /tmp/mojo-test && cd /tmp/mojo-test");
  for (const [name, check] of Object.entries(programs)) {
    const path = name === "gpu_hello" ? `${notebooks}/${name}.mojo` : `demos/mojo/target/test/fixtures/${name}.mojo`;
    await run(`${writeCommand(`${name}.mojo`, await readFile(new URL(path, root), "utf8"))} && mojo build ${name}.mojo`);
    const shown = await page.evaluate(() => __dolly.gpu.stats?.frames ?? 0);
    await run(check);
    if (name === "present") assert.ok(await page.evaluate(() => __dolly.gpu.stats?.frames ?? 0) >= shown + 60, "60 frames shown");
  }
});
