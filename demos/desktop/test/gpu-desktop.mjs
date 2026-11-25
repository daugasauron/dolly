// The desktop on a real WebGPU adapter (Chrome on Vulkan, or the installed Firefox, docs/gpu.md),
// on the private X display DISPLAY names, for the tests of gpu@0 programs in X windows: the page
// opened and its taskbar up, and what those tests read off the screen and type into it.
import assert from "node:assert/strict";
import { chromium } from "playwright-core";
import { launchInstalledFirefox } from "../../../test/browser.mjs";
import { startBrowserServer } from "../../../test/browser-server.mjs";
import { snapshotDisplay } from "../../browser.mjs";

export const evidence = new URL("../../../build/desktop-evidence/", import.meta.url).pathname;
export const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
export const accent = [0xf2, 0xd4, 0x5c], text = [0xe8, 0xe3, 0xd7];
// amy-gui's categories tab, and a tile's install button by its category's row and its place.
const packages = { x: 761, y: 143 };
export const categoriesTab = [packages.x + 42, packages.y + 13, 80, 18];
export const install = (row, place) => [packages.x + 74 + place * 148, packages.y + 175 + row * 156];

const shifted = { ">": "Period", "&": "Digit7", "+": "Equal", '"': "Quote", "_": "Minus", "$": "Digit4", "(": "Digit9", ")": "Digit0" };
export async function type(page, characters) {
  for (const character of characters) {
    if (shifted[character]) await page.keyboard.press(`Shift+${shifted[character]}`);
    else if (/[A-Z]/.test(character)) await page.keyboard.press(`Shift+Key${character}`);
    else await page.keyboard.press(character === " " ? "Space" : character === "\n" ? "Enter" : character);
  }
}
// How many pixels of the box are within the tolerance of the colour.
export const near = (page, [x, y, w, h], [r, g, b], tolerance = 30) => snapshotDisplay(page).then(() => page.evaluate(([x, y, w, h, r, g, b, tolerance]) => {
  const data = displaySnapshot.getContext("2d").getImageData(x, y, w, h).data;
  let count = 0;
  for (let i = 0; i < data.length; i += 4) count += Math.abs(data[i] - r) + Math.abs(data[i + 1] - g) + Math.abs(data[i + 2] - b) < tolerance;
  return count;
}, [x, y, w, h, r, g, b, tolerance]));
// The screen kept, and its pixels that differ now with how many colours they have.
export const keep = page => snapshotDisplay(page).then(() => page.evaluate(() => { window.kept = displaySnapshot.getContext("2d").getImageData(0, 0, 1600, 900).data; }));
export const changed = page => snapshotDisplay(page).then(() => page.evaluate(() => {
  const data = displaySnapshot.getContext("2d").getImageData(0, 0, 1600, 900).data, colours = new Set();
  let pixels = 0;
  for (let i = 0; i < data.length; i += 4) {
    if (Math.abs(data[i] - kept[i]) + Math.abs(data[i + 1] - kept[i + 1]) + Math.abs(data[i + 2] - kept[i + 2]) <= 40) continue;
    pixels++;
    colours.add(data[i] << 16 | data[i + 1] << 8 | data[i + 2]);
  }
  return { pixels, colours: colours.size };
}));
// The taskbar's buttons' names and its clock, in the accent while it shows.
export const taskbar = async page => await near(page, [58, 3, 280, 16], accent) > 300 && await near(page, [1460, 3, 136, 16], accent) > 100;
export const at = (page, x, y) => page.evaluate(([x, y]) => {
  const canvas = document.querySelector("#display"), bounds = canvas.getBoundingClientRect();
  const scale = Math.min(bounds.width / canvas.width, bounds.height / canvas.height);
  return [bounds.left + (bounds.width - canvas.width * scale) / 2 + (x + 0.5) * scale,
    bounds.top + (bounds.height - canvas.height * scale) / 2 + (y + 0.5) * scale];
}, [x, y]);
export async function click(page, [x, y]) {
  await page.mouse.move(...await at(page, x, y));
  await sleep(400);
  await page.mouse.down();
  await sleep(120);
  await page.mouse.up();
}
// Each check until it holds, a second apart; past the seconds, a screenshot and the failure.
export async function until(page, name, condition, seconds, failure) {
  for (const started = performance.now(); !await condition(); await sleep(1000)) {
    if (performance.now() - started < seconds * 1000) continue;
    await page.screenshot({ path: `${evidence}${name}-failed.png` });
    throw new Error(failure);
  }
}
// Ghostty, opened with its keys, and the page's frames counted (gpu@0's, X windows' too).
export async function ghostty(page, name) {
  await page.mouse.move(...await at(page, 800, 700));
  await page.keyboard.press("Control+Alt+Enter");
  await until(page, name, async () => await near(page, [95, 110, 400, 100], text) > 50, 120, "Ghostty's window");
  await sleep(2000);
}
export const gpuFrames = page => page.evaluate(() => __dolly.gpu.stats?.frames ?? 0);

// The desktop in the browser named, on a real adapter, its taskbar up, for the test (given the page
// and the browser); its WebGPU and page errors collected; the server and browser closed after it.
export async function desktop(name, test) {
  assert.ok(["chromium", "firefox"].includes(name));
  const server = await startBrowserServer(new URL("../../..", import.meta.url).pathname, "desktop");
  const browser = await (name === "firefox" ? launchInstalledFirefox() : chromium.launch({ channel: "chrome", headless: false,
    args: ["--no-sandbox", "--ozone-platform=x11", "--enable-unsafe-webgpu", "--use-angle=vulkan", "--enable-features=Vulkan,VulkanFromANGLE"] }));
  const deadline = setTimeout(() => void browser.close(), 1_800_000);
  try {
    const page = await browser.newPage({ viewport: { width: 1600, height: 900 } }), errors = [];
    page.setDefaultTimeout(0);
    page.on("pageerror", error => errors.push(error.message));
    page.on("console", message => { if (message.text().startsWith("Dolly GPU:")) errors.push(message.text()); });
    await page.addInitScript(policy => { globalThis.DOLLY_HTTP_POLICY = policy; }, { rules: [] });
    await page.goto(`${server.origin}/desktop/`);
    await page.waitForFunction(() => ["ready", "failed"].includes(document.documentElement.dataset.dollyStatus), null, { timeout: 240_000 });
    assert.equal(await page.evaluate(() => document.documentElement.dataset.dollyStatus), "ready");
    await page.waitForFunction(() => __dolly.transport.graphicsActive() && document.querySelector("#display").width === 1600,
      null, { timeout: 120_000, polling: 100 });
    await until(page, name, () => taskbar(page), 120, "the desktop's taskbar");
    await test(page, browser);
    assert.deepEqual(errors, [], `${name}: no WebGPU or page errors`);
  } finally {
    clearTimeout(deadline);
    await browser.close();
    await server.close();
  }
}
// The X server ended from Ghostty, then the page's shell runs the command: its status and screen.
export async function afterX(page, command) {
  await page.mouse.click(...await at(page, 400, 400));
  await sleep(1000);
  await type(page, "kill $(cat /tmp/.X0-pid)\n");
  await page.evaluate(() => __dolly.waitForInteractiveTerminal(/dolly:[^\n]*\$\s*$/, "shell"));
  const status = await page.evaluate(command => __dolly.submit(command), command);
  return { status, screen: await page.evaluate(() => __dolly.visibleTerminalText()) };
}
