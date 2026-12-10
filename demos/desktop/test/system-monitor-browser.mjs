// The System Monitor on the desktop: Ctrl+Alt+S opens it, its Programs meter (the accent bar at its
// top left) showing the programs' memory of the budget, as the kernel's /proc/memory lists it. Once
// Ladybird has started, its processes take more of the budget: the meter of a monitor opened then
// (over Ladybird's window, where IceWM may put it on the first) is longer.
// Usage: [DOLLY_BROWSER=firefox] node demos/desktop/test/system-monitor-browser.mjs
import assert from "node:assert/strict";
import { mkdir } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { accent, at, click, closeStartBrowser, evidence, focusedFrame, near, sleep, taskbar, until } from "./gpu-desktop.mjs";

// The accent pixels of the focused monitor's Programs meter, the left half of its first rows under
// the title bar, once the window is up and two readings agree.
async function programsMeter(page, name) {
  let frame = null, before = -1, now = 0;
  await until(page, name, async () => {
    frame = await focusedFrame(page);
    if (!frame) return false;
    [before, now] = [now, await near(page, [frame[0] + 4, frame[1] + 24, Math.floor((frame[2] - frame[0]) / 2), 60], accent)];
    return now > 500 && now === before;
  }, 120, "the System Monitor's window and its Programs meter");
  return { frame, pixels: now };
}

for (const browser of browsers) await demoTest("system monitor", { image: "desktop", timeout: 900_000, browser }, async ({ open }) => {
  await mkdir(evidence, { recursive: true });
  const name = `${browser}-system-monitor`;
  const { page } = await open({ prompt: null, viewport: { width: 1600, height: 900 } });
  await page.waitForFunction(() => __dolly.transport.graphicsActive() && document.querySelector("#display").width === 1600, null, { timeout: 120_000, polling: 100 });
  await until(page, name, () => taskbar(page), 120, "the desktop's taskbar");
  await closeStartBrowser(page, name);
  await click(page, [1000, 450]);
  await page.keyboard.press("Control+Alt+s");
  const first = await programsMeter(page, name);
  await page.screenshot({ path: `${evidence}${name}.png` });
  await page.mouse.move(...await at(page, 1000, 450));
  await page.keyboard.press("Control+Alt+b");
  await sleep(30_000);
  await page.keyboard.press("Control+Alt+s");
  let second = first;
  await until(page, name, async () => {
    second = await programsMeter(page, name);
    return second.pixels > first.pixels + 200;
  }, 180, "a monitor opened over Ladybird shows a longer Programs meter");
  await page.screenshot({ path: `${evidence}${name}-ladybird.png` });
  console.log(`system monitor ${browser}: the Programs meter ${first.pixels} accent pixels, ${second.pixels} with Ladybird`);
  assert.ok(second.pixels > first.pixels);
});
