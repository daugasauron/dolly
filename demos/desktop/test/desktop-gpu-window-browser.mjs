// gpu@0's frames in an X window on the desktop (gpu-desktop.mjs): amy installs gpu-window in
// Ghostty, whose 1280x720 window shows a colour that changes each frame. libdolly-gpu opens its
// surface offscreen, reads each frame back (READ of handle 0) and SDL's x11 driver puts it in the
// window; nothing of it reaches the page but through X. The program prints the milliseconds a
// frame and its batch took (the read-back and the put are in the batch), which the page's shell
// reads once the X server ends. Then gpu-window alone on the page, for the same numbers there.
// Usage: [DOLLY_BROWSER=firefox] node demos/desktop/test/desktop-gpu-window-browser.mjs
import assert from "node:assert/strict";
import { startBrowserServer } from "../../../test/browser-server.mjs";
import { browsers } from "../../browsers.mjs";
import { installProbe } from "../../browser.mjs";
import { afterX, changed, desktop, evidence, ghostty, gpuFrames, keep, sleep, type, until } from "./gpu-desktop.mjs";

const measured = /gpu-window: (\d+) frames of 1280x720 in [\d.]+ s, ([\d.]+) ms a frame, ([\d.]+) ms of it in its batch/;

for (const name of browsers) await desktop(name, async (page, browser) => {
  await ghostty(page, name);
  await keep(page);
  await type(page, "amy install gpu-window > /tmp/amy 2>&1; gpu-window 30 > /tmp/gpu-window 2>&1 &\n");
  await until(page, name, async () => (await changed(page)).pixels > 600_000, 300, "gpu-window's X window shows");
  await sleep(3000);
  // Its colour changes frame to frame: the window differs from itself half a second later.
  await keep(page);
  await sleep(500);
  assert.ok((await changed(page)).pixels > 600_000, "the window's frames change");
  const before = await gpuFrames(page);
  await sleep(5000);
  console.log(`desktop gpu-window ${name}: gpu@0 drew ${((await gpuFrames(page) - before) / 5).toFixed(1)} frames a second of its 1280x720 window`);
  await page.screenshot({ path: `${evidence}${name}-gpu-window.png` });
  // The program's own numbers, once it has drawn for its 30 s.
  await sleep(30_000);
  const { status, screen } = await afterX(page, "grep -q 'gpu-window installed' /tmp/amy && cat /tmp/gpu-window");
  assert.equal(status, 0);
  const onX = screen.match(measured);
  assert.ok(onX, "gpu-window printed its numbers");
  console.log(`desktop gpu-window ${name}: on X, ${onX[1]} frames, ${onX[2]} ms a frame, ${onX[3]} ms in its batch with the read-back and the put`);

  // Alone on the page: no X server, the page shows the surface; the same numbers.
  const server = await startBrowserServer(new URL("../../..", import.meta.url).pathname, "gpu-window");
  try {
    const probe = await installProbe("gpu-window"), alone = await browser.newPage({ viewport: { width: 1600, height: 900 } }), gpuErrors = [];
    alone.setDefaultTimeout(0);
    alone.on("console", message => { if (message.text().startsWith("Dolly GPU:")) gpuErrors.push(message.text()); });
    await alone.addInitScript(policy => { globalThis.DOLLY_HTTP_POLICY = policy; }, { rules: [] });
    await probe.setup(alone);
    await alone.goto(`${server.origin}${probe.path}`);
    await alone.waitForFunction(() => document.documentElement.dataset.dollyStatus === "ready", null, { timeout: 240_000 });
    await alone.evaluate(() => __dolly.waitForInteractiveTerminal(/dolly:[^\n]*\$\s*$/, "shell"));
    assert.equal(await alone.evaluate(command => __dolly.submit(command), "gpu-window 10"), 0);
    const onPage = (await alone.evaluate(() => __dolly.visibleTerminalText())).match(measured);
    assert.ok(onPage, "gpu-window printed its numbers on the page");
    console.log(`desktop gpu-window ${name}: on the page, ${onPage[1]} frames, ${onPage[2]} ms a frame, ${onPage[3]} ms in its batch`);
    // (The install probe's session storage, set on every frame, throws in Firefox's blank one.)
    assert.deepEqual(gpuErrors, [], `${name}: no WebGPU errors alone`);
  } finally {
    await server.close();
  }
  console.log(`desktop gpu-window: ${name} passed`);
});
