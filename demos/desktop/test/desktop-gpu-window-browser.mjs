// gpu@0's frames in an X window on the desktop (gpu-desktop.mjs): amy installs gpu-window in
// Ghostty, whose 1280x720 window shows a colour that changes each frame. libdolly-gpu opens its
// surface offscreen, reads each frame back (READ of handle 0) and SDL's x11 driver puts it in the
// window; nothing of it reaches the page but through X. The program prints the milliseconds a
// frame and its batch took (the read-back and the put are in the batch), which the page's shell
// reads once the X server ends. Fullscreen (Ctrl+Alt+Shift+F), its window covers the screen with
// nothing over it, and the page shows its frames itself (gpu@0's SHOW), with no read-back. The bar
// at the top edge, a window over it, brings the read-back back while it is open, and the chord
// again the X window. Then gpu-window alone on the page, for the same numbers there.
// Usage: [DOLLY_BROWSER=firefox] node demos/desktop/test/desktop-gpu-window-browser.mjs
import assert from "node:assert/strict";
import { startBrowserServer } from "../../../test/browser-server.mjs";
import { browsers } from "../../browsers.mjs";
import { installProbe } from "../../browser.mjs";
import { afterX, at, changed, desktop, evidence, ghostty, gpuFrames, keep, sleep, taskbar, type, until } from "./gpu-desktop.mjs";

const measured = /gpu-window: (\d+) frames of 1280x720 in [\d.]+ s, ([\d.]+) ms a frame, ([\d.]+) ms of it in its batch/;

for (const name of browsers) await desktop(name, async (page, browser) => {
  await ghostty(page, name);
  await keep(page);
  await type(page, "amy install gpu-window > /tmp/amy 2>&1; gpu-window 120 > /tmp/gpu-window 2>&1 &\n");
  await until(page, name, async () => (await changed(page)).pixels > 600_000, 300, "gpu-window's X window shows");
  await sleep(3000);
  // Its colour changes frame to frame: the window differs from itself. A screenshot, not one
  // alone: Firefox's, loaded, may lack the display's frame (desktop-clipboard, 16 December).
  await keep(page);
  await until(page, name, async () => (await changed(page)).pixels > 600_000, 10, "the window's frames change");
  const before = await gpuFrames(page);
  await sleep(5000);
  console.log(`desktop gpu-window ${name}: gpu@0 drew ${((await gpuFrames(page) - before) / 5).toFixed(1)} frames a second of its 1280x720 window`);
  await page.screenshot({ path: `${evidence}${name}-gpu-window.png` });

  // Fullscreen: shown by the page once fullscreen-bar's note (4 s) is gone; the bar at the top edge
  // hides it while it is open; the chord leaves fullscreen and the X window has the frames again.
  const shown = () => page.evaluate(() => !document.querySelector("#gpu-display").parentElement.hidden);
  await page.keyboard.press("Control+Alt+Shift+KeyF");
  await until(page, name, shown, 20, "the page did not show gpu-window's frames fullscreen");
  const shownFrom = await gpuFrames(page);
  await sleep(5000);
  const fullscreen = ((await gpuFrames(page) - shownFrom) / 5).toFixed(1);
  await page.screenshot({ path: `${evidence}${name}-gpu-window-shown.png` });
  await page.mouse.move(...await at(page, 800, 300));
  await page.mouse.move(...await at(page, 800, 0), { steps: 5 });
  await until(page, name, async () => !await shown(), 10, "the bar at the top edge left gpu-window shown");
  await page.mouse.move(...await at(page, 800, 450), { steps: 5 });
  await until(page, name, shown, 20, "gpu-window was not shown again once the bar went");
  await page.keyboard.press("Control+Alt+Shift+KeyF");
  await until(page, name, async () => !await shown() && await taskbar(page), 20, "gpu-window stayed shown after fullscreen");
  await keep(page);
  await until(page, name, async () => (await changed(page)).pixels > 600_000, 10, "the X window's frames change again");
  console.log(`desktop gpu-window ${name}: fullscreen and shown by the page, gpu@0 drew ${fullscreen} frames a second`);
  // The program's own numbers, which it prints when its window is closed (Ctrl+Alt+W) as at the end
  // of its 120 s: gpu@0 then draws no more frames.
  await page.keyboard.press("Control+Alt+w");
  await until(page, name, async () => { const drawn = await gpuFrames(page); await sleep(1000); return await gpuFrames(page) === drawn; }, 30,
    "gpu-window drew on after its window was closed");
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
