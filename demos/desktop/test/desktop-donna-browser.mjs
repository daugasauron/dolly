// Donna from the desktop's package manager: Ctrl+Alt+P opens amy-gui on its categories; at their
// end, System's first tile is Donna's. Its install opens it (donna run): a GTK window in IceWM's
// frame, on Donna's first screen, whose first choice, the command line, Enter takes: a nested
// Dolly session, where echo $((6*7)) prints the line that echo 42 prints.
// It needs the donna package in the site's index (a 9 GB image build).
// Usage: [DOLLY_BROWSER=firefox] node demos/desktop/test/desktop-donna-browser.mjs
import assert from "node:assert/strict";
import { mkdir } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, framePoint, snapshotDisplay } from "../../browser.mjs";
import { closeStartBrowser, windowFrame } from "./gpu-desktop.mjs";

const evidence = new URL("../../../build/desktop-evidence/", import.meta.url).pathname;
const at = (page, x, y) => framePoint(page, x + 0.5, y + 0.5);
const accent = [0xf2, 0xd4, 0x5c];
const programs = [58, 3, 280, 16], clock = [1460, 3, 136, 16];
// amy-gui's contents start at (761, 143) (~/.icewm/winoptions), 640 high: the categories tab, and,
// scrolled to the end, the last category's first tile's install button.
const packages = { x: 761, y: 143 };
const categoriesTab = [packages.x + 42, packages.y + 13, 80, 18], donnaInstall = [packages.x + 222, packages.y + 572];
const shifted = { "$": "Digit4", "(": "Digit9", ")": "Digit0", "*": "Digit8" };
async function type(page, text) {
  for (const character of text) {
    if (shifted[character]) await page.keyboard.press(`Shift+${shifted[character]}`);
    else await page.keyboard.press(character === " " ? "Space" : character === "\n" ? "Enter" : character);
  }
}
const near = async (page, [x, y, w, h], [r, g, b], tolerance = 30) => { await snapshotDisplay(page); return page.evaluate(([x, y, w, h, r, g, b, tolerance]) => {
  const data = displaySnapshot.getContext("2d").getImageData(x, y, w, h).data;
  let count = 0;
  for (let i = 0; i < data.length; i += 4) count += Math.abs(data[i] - r) + Math.abs(data[i + 1] - g) + Math.abs(data[i + 2] - b) < tolerance;
  return count;
}, [x, y, w, h, r, g, b, tolerance]); };
// A box's lines of text, top to bottom, each a digest of its lit pixels (donna-browser.mjs's).
const lines = async (page, box) => { await snapshotDisplay(page); return page.evaluate(([x, y, width, height]) => {
  const data = displaySnapshot.getContext("2d").getImageData(x, y, width, height).data;
  const lit = (column, row) => [0, 1, 2].some(channel => data[(row * width + column) * 4 + channel] !== data[channel]);
  const found = [];
  let digest = 0, top = -1;
  for (let row = 0; row <= height; row++) {
    let any = false;
    for (let column = 0; row < height && column < width; column++) {
      if (!lit(column, row)) continue;
      if (top < 0) top = row;
      any = true;
      digest = (digest * 31 + column * 4099 + (row - top) * 7 + data[(row * width + column) * 4]) >>> 0;
    }
    if (!any && top >= 0) { found.push(digest); digest = 0; top = -1; }
  }
  return found;
}, box); };
async function settled(page, box, enough, what, timeout, quiet = 5000) {
  const started = performance.now();
  for (let before = "", since = started; ;) {
    const now = await lines(page, box), text = now.join();
    if (text !== before) [before, since] = [text, performance.now()];
    else if (performance.now() - since > quiet && enough(now)) return now;
    assert.ok(performance.now() - started < timeout, what);
    await delay(500);
  }
}

for (const browser of browsers) await demoTest("desktop donna", { image: "desktop", timeout: 1_800_000, browser }, async ({ open }) => {
  await mkdir(evidence, { recursive: true });
  const { page } = await open({ prompt: null, viewport: { width: 1600, height: 900 } });
  await page.waitForFunction(() => __dolly.transport.graphicsActive() && document.querySelector("#display").width === 1600, null, { timeout: 120_000, polling: 100 });
  for (let tries = 0; !(await near(page, programs, accent) > 300 && await near(page, clock, accent) > 100); tries++) {
    assert.ok(tries < 240, "no taskbar");
    await delay(500);
  }
  await closeStartBrowser(page, browser);
  await page.mouse.move(...await at(page, 1100, 500));
  await page.keyboard.press("Control+Alt+p");
  for (let tries = 0; await near(page, categoriesTab, accent) < 800; tries++) { assert.ok(tries < 240, "amy-gui shows no categories"); await delay(500); }
  // The categories' end: System, Donna second, after the System Monitor.
  for (let notch = 0; notch < 30; notch++) await page.mouse.wheel(0, 120);
  await delay(2000);
  await page.screenshot({ path: `${evidence}${browser}-categories-system.png` });
  await page.mouse.move(...await at(page, ...donnaInstall));
  await delay(400);
  await page.mouse.down();
  await delay(120);
  await page.mouse.up();
  const started = performance.now();
  // Donna's window, focused once it opens (its frame in the accent, left of amy-gui's), and its
  // terminal inside the frame: lines read against the window's own background, not the wallpaper.
  let frame = null;
  for (; !(frame && frame[0] < packages.x - 10); await delay(1000)) {
    assert.ok(performance.now() - started < 600_000, "Donna's window never opened");
    frame = await windowFrame(page, browser, "Donna").catch(() => null);
  }
  const terminal = [frame[0] + 4, frame[1] + 24, frame[2] - frame[0] - 8, frame[3] - frame[1] - 28];
  // The first screen: its heading and its first button in the accent.
  for (let tries = 0; await near(page, terminal, accent) < 500; tries++) {
    assert.ok(tries < 600, "Donna's first screen never came");
    await delay(1000);
  }
  await page.screenshot({ path: `${evidence}${browser}-donna-first-screen.png` });
  await page.keyboard.press("Enter");
  const booted = await settled(page, terminal, shown => shown.length > 0, "Donna's nested session shows its prompt", 1_200_000);
  console.log(`desktop donna ${browser}: the nested prompt ${((performance.now() - started) / 1000).toFixed(0)} s after the press`);
  await page.screenshot({ path: `${evidence}${browser}-donna-prompt.png` });
  await type(page, "echo $((6*7))\n");
  await settled(page, terminal, shown => shown.length === booted.length + 2, "the nested shell answers", 300_000);
  await type(page, "echo 42\n");
  const shown = await settled(page, terminal, shown => shown.length === booted.length + 4, "the nested shell answers again", 300_000);
  const [arithmetic, answer, literal, same] = shown.slice(-5);
  assert.equal(answer, same, "echo $((6*7)) prints the line echo 42 prints");
  assert.equal(new Set([arithmetic, answer, literal]).size, 3, "three different lines");
});
