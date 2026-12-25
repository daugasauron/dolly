// The browser takes cher's graphics device, as a phone does from a page in the background: cher starts
// again on a new one, three times in a minute, and the fourth loss leaves the recovery shell.
// Usage: node demos/cher/test/cher-again-browser.mjs
import { demoTest } from "../../browser.mjs";
import { until } from "./windows.mjs";

// In the GPU's Worker: its devices, in the order they were made.
const devices = `{ const make = GPUAdapter.prototype.requestDevice; globalThis.devices = [];
  GPUAdapter.prototype.requestDevice = async function (...wanted) { const device = await make.apply(this, wanted); devices.push(device); return device; }; }\n`;

await demoTest("cher after a lost device", { image: "cher", webgpu: "window", timeout: 180_000 }, async ({ open }) => {
  const { page } = await open({ prompt: null, setup: page => page.route("**/host/gpu/worker.mjs", async route => {
    const response = await route.fetch();
    await route.fulfill({ response, body: devices + await response.text() });
  }) });
  const worker = () => page.workers().find(worker => worker.url().endsWith("/host/gpu/worker.mjs"));
  const text = () => page.evaluate(() => __dolly.visibleTerminalText()), frames = () => page.evaluate(() => __dolly.gpu?.stats?.frames ?? 0);
  await until("cher's first frame", async () => await frames() > 0, 60_000);
  for (let loss = 1; loss <= 4; loss++) {
    const before = await worker().evaluate(() => { devices.at(-1).destroy(); return devices.length; });
    // Idle, cher meets the loss at its next picture: a key asks for one.
    if (loss < 4) await until(`cher on a new device after loss ${loss}`, async () => {
      await page.keyboard.press("`");
      return await worker().evaluate(before => devices.length > before, before) && !(await page.evaluate(() => __dolly.gpu?.error)) && await frames() > 0;
    }, 60_000);
    else await until("the recovery shell offered after the fourth loss", async () => {
      await page.keyboard.press("`");
      return /cher has ended/.test(await text());
    }, 60_000);
  }
});
