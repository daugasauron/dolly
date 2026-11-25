// gpu@0's frames in an X window on the desktop, on a real adapter (Chrome on Vulkan, or the
// installed Firefox, docs/gpu.md), on the private X display DISPLAY names: amy installs gpu-window
// in Ghostty, whose 1280x720 window shows a colour that changes each frame. libdolly-gpu opens its
// surface offscreen, reads each frame back (READ of handle 0) and SDL's x11 driver puts it in the
// window; nothing of it reaches the page but through X. The program prints the milliseconds a
// frame and its batch took (the read-back and the put are in the batch), which the page's shell
// reads once the X server ends. Then gpu-window alone on the page, for the same numbers there.
// Usage: [DOLLY_BROWSER=firefox] node demos/desktop/test/desktop-gpu-window-browser.mjs
import assert from "node:assert/strict";
import { chromium } from "playwright-core";
import { launchInstalledFirefox } from "../../../test/browser.mjs";
import { startBrowserServer } from "../../../test/browser-server.mjs";
import { browsers } from "../../browsers.mjs";
import { installProbe, snapshotDisplay } from "../../browser.mjs";

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const accent = [0xf2, 0xd4, 0x5c], text = [0xe8, 0xe3, 0xd7];
const shifted = { ">": "Period", "&": "Digit7", "$": "Digit4", "(": "Digit9", ")": "Digit0" };
async function type(page, characters) {
  for (const character of characters) {
    if (shifted[character]) await page.keyboard.press(`Shift+${shifted[character]}`);
    else if (/[A-Z]/.test(character)) await page.keyboard.press(`Shift+Key${character}`);
    else await page.keyboard.press(character === " " ? "Space" : character === "\n" ? "Enter" : character);
  }
}
const near = (page, [x, y, w, h], [r, g, b], tolerance = 30) => snapshotDisplay(page).then(() => page.evaluate(([x, y, w, h, r, g, b, tolerance]) => {
  const data = displaySnapshot.getContext("2d").getImageData(x, y, w, h).data;
  let count = 0;
  for (let i = 0; i < data.length; i += 4) count += Math.abs(data[i] - r) + Math.abs(data[i + 1] - g) + Math.abs(data[i + 2] - b) < tolerance;
  return count;
}, [x, y, w, h, r, g, b, tolerance]));
// The screen kept, and how many of its pixels differ now.
const keep = page => snapshotDisplay(page).then(() => page.evaluate(() => { window.kept = displaySnapshot.getContext("2d").getImageData(0, 0, 1600, 900).data; }));
const changed = page => snapshotDisplay(page).then(() => page.evaluate(() => {
  const data = displaySnapshot.getContext("2d").getImageData(0, 0, 1600, 900).data;
  let count = 0;
  for (let i = 0; i < data.length; i += 4) count += Math.abs(data[i] - kept[i]) + Math.abs(data[i + 1] - kept[i + 1]) + Math.abs(data[i + 2] - kept[i + 2]) > 40;
  return count;
}));
const at = (page, x, y) => page.evaluate(([x, y]) => {
  const canvas = document.querySelector("#display"), bounds = canvas.getBoundingClientRect();
  const scale = Math.min(bounds.width / canvas.width, bounds.height / canvas.height);
  return [bounds.left + (bounds.width - canvas.width * scale) / 2 + (x + 0.5) * scale,
    bounds.top + (bounds.height - canvas.height * scale) / 2 + (y + 0.5) * scale];
}, [x, y]);
const frames = page => page.evaluate(() => Number(document.documentElement.dataset.frameSequence ?? 0));
const launch = name => name === "firefox" ? launchInstalledFirefox() : chromium.launch({ channel: "chrome", headless: false,
  args: ["--no-sandbox", "--ozone-platform=x11", "--enable-unsafe-webgpu", "--use-angle=vulkan", "--enable-features=Vulkan,VulkanFromANGLE"] });
async function opened(browser, origin, path, setup) {
  const page = await browser.newPage({ viewport: { width: 1600, height: 900 } }), errors = [], gpuErrors = [];
  page.setDefaultTimeout(0);
  page.on("pageerror", error => errors.push(error.message));
  page.on("console", message => { if (message.text().startsWith("Dolly GPU:")) gpuErrors.push(message.text()); });
  await page.addInitScript(policy => { globalThis.DOLLY_HTTP_POLICY = policy; }, { rules: [] });
  await setup?.(page);
  await page.goto(`${origin}${path}`);
  await page.waitForFunction(() => ["ready", "failed"].includes(document.documentElement.dataset.dollyStatus), null, { timeout: 240_000 });
  assert.equal(await page.evaluate(() => document.documentElement.dataset.dollyStatus), "ready");
  return { page, errors, gpuErrors };
}
const measured = /gpu-window: (\d+) frames of 1280x720 in [\d.]+ s, ([\d.]+) ms a frame, ([\d.]+) ms of it in its batch/;

for (const name of browsers) {
  assert.ok(["chromium", "firefox"].includes(name));
  const server = await startBrowserServer(new URL("../../..", import.meta.url).pathname, "desktop");
  const browser = await launch(name);
  const deadline = setTimeout(() => void browser.close(), 1_200_000);
  try {
    const { page, errors, gpuErrors } = await opened(browser, server.origin, "/desktop/");
    await page.waitForFunction(() => __dolly.transport.graphicsActive() && document.querySelector("#display").width === 1600,
      null, { timeout: 120_000, polling: 100 });
    for (let tries = 0; !(await near(page, [58, 3, 280, 16], accent) > 300 && await near(page, [1460, 3, 136, 16], accent) > 100); tries++) {
      assert.ok(tries < 240, "the desktop's taskbar");
      await sleep(500);
    }
    await page.mouse.move(...await at(page, 800, 700));
    await page.keyboard.press("Control+Alt+Enter");
    for (let tries = 0; await near(page, [95, 110, 400, 100], text) < 50; tries++) { assert.ok(tries < 240, "Ghostty's window"); await sleep(500); }
    await sleep(2000);
    await keep(page);
    await type(page, "amy install gpu-window > /tmp/amy 2>&1; gpu-window 30 > /tmp/gpu-window 2>&1 &\n");
    const started = performance.now();
    while (await changed(page) < 600_000) {
      assert.ok(performance.now() - started < 300_000, "gpu-window's X window shows");
      await sleep(1000);
    }
    await sleep(3000);
    // Its colour changes frame to frame: the window differs from itself half a second later.
    await keep(page);
    await sleep(500);
    assert.ok(await changed(page) > 600_000, "the window's frames change");
    const before = await frames(page);
    await sleep(5000);
    const rate = (await frames(page) - before) / 5;
    console.log(`desktop gpu-window ${name}: the X server showed ${rate.toFixed(1)} frames a second of its 1280x720 window`);
    await page.screenshot({ path: "build/desktop-evidence/" + `${name}-gpu-window.png` });
    // The program's own numbers: the X server ends after it, and the page's shell reads them.
    await sleep(30_000);
    // Ghostty's window, under the pointer and focused again once gpu-window's has gone.
    await page.mouse.click(...await at(page, 400, 400));
    await sleep(1000);
    await page.screenshot({ path: "build/desktop-evidence/" + `${name}-gpu-window-ended.png` });
    await type(page, "kill $(cat /tmp/.X0-pid)\n");
    await page.evaluate(() => __dolly.waitForInteractiveTerminal(/dolly:[^\n]*\$\s*$/, "shell")).catch(async error => {
      await page.screenshot({ path: "build/desktop-evidence/" + `${name}-gpu-window-failed.png` });
      throw error;
    });
    assert.equal(await page.evaluate(command => __dolly.submit(command), "grep -q 'gpu-window installed' /tmp/amy && cat /tmp/gpu-window"), 0);
    const onX = (await page.evaluate(() => __dolly.visibleTerminalText())).match(measured);
    assert.ok(onX, "gpu-window printed its numbers");
    console.log(`desktop gpu-window ${name}: on X, ${onX[1]} frames, ${onX[2]} ms a frame, ${onX[3]} ms in its batch with the read-back and the put`);
    assert.deepEqual([...errors, ...gpuErrors], [], `${name}: no WebGPU or page errors`);
    await page.close();

    // Alone on the page: no X server, the page shows the surface; the same numbers.
    const aloneServer = await startBrowserServer(new URL("../../..", import.meta.url).pathname, "gpu-window");
    const probe = await installProbe("gpu-window");
    const alone = await opened(browser, aloneServer.origin, probe.path, probe.setup);
    await alone.page.evaluate(() => __dolly.waitForInteractiveTerminal(/dolly:[^\n]*\$\s*$/, "shell"));
    assert.equal(await alone.page.evaluate(command => __dolly.submit(command), "gpu-window 10"), 0);
    const onPage = (await alone.page.evaluate(() => __dolly.visibleTerminalText())).match(measured);
    assert.ok(onPage, "gpu-window printed its numbers on the page");
    console.log(`desktop gpu-window ${name}: on the page, ${onPage[1]} frames, ${onPage[2]} ms a frame, ${onPage[3]} ms in its batch`);
    // (The install probe's session storage, set on every frame, throws in Firefox's blank one.)
    assert.deepEqual(alone.gpuErrors, [], `${name}: no WebGPU errors alone`);
    await aloneServer.close();
    console.log(`desktop gpu-window: ${name} passed`);
  } finally {
    clearTimeout(deadline);
    await browser.close();
    await server.close();
  }
}
