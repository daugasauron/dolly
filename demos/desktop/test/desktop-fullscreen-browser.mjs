// Fullscreen on the desktop: Ladybird, showing a page whose box moves without end, goes fullscreen
// with Ctrl+Alt+Shift+F: its window covers the screen, the taskbar too, and fullscreen-bar's note
// says how to leave. The pointer at the top edge brings the bar, whose press leaves fullscreen; the
// chord enters and leaves again. Mousepad does the same. The frames presented each second, in a
// maximized window and fullscreen, are printed.
// Usage: [DOLLY_BROWSER=firefox] node demos/desktop/test/desktop-fullscreen-browser.mjs
import assert from "node:assert/strict";
import { mkdir } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, framePoint, snapshotDisplay } from "../../browser.mjs";

const evidence = new URL("../../../build/desktop-evidence/", import.meta.url).pathname;
const accent = [0xf2, 0xd4, 0x5c], orange = [0xe0, 0x60, 0x10];
// The taskbar's buttons' names and its clock, in the accent while the taskbar shows; the note under
// the screen's top; the bar at the top edge.
const programs = [58, 3, 280, 16], clock = [1460, 3, 136, 16], noteArea = [300, 30, 1000, 50], barArea = [0, 0, 1600, 31];
const near = async (page, [x, y, w, h], [r, g, b], tolerance = 30) => { await snapshotDisplay(page); return page.evaluate(([x, y, w, h, r, g, b, tolerance]) => {
  const data = displaySnapshot.getContext("2d").getImageData(x, y, w, h).data;
  let count = 0;
  for (let i = 0; i < data.length; i += 4) count += Math.abs(data[i] - r) + Math.abs(data[i + 1] - g) + Math.abs(data[i + 2] - b) < tolerance;
  return count;
}, [x, y, w, h, r, g, b, tolerance]); };
let shown = null;
async function until(condition, tries, failure) {
  for (let tried = 0; !await condition(); tried++) {
    if (tried > tries) {
      await shown?.screenshot({ path: `${evidence}fullscreen-failed.png` });
      throw new Error(await failure());
    }
    await delay(500);
  }
}
const at = (page, x, y) => framePoint(page, x + 0.5, y + 0.5);
async function click(page, [x, y]) {
  await page.mouse.move(...await at(page, x, y));
  await delay(400);
  await page.mouse.down();
  await delay(120);
  await page.mouse.up();
}
// X maps keys, not characters: a shifted character is Shift and its key.
async function type(page, text) {
  for (const character of text) await page.keyboard.press(character === ":" ? "Shift+Semicolon" : character === "\n" ? "Enter" : character);
}
// A page whose orange box crosses it without end.
async function serveSite(request, response, path, headers) {
  if (path !== "/fixture/fullscreen/moving.html") return false;
  response.writeHead(200, { ...headers, "content-type": "text/html" });
  response.end(`<!DOCTYPE html><body style="margin:0;background:#202020">
    <div style="position:absolute;top:200px;width:200px;height:200px;background:#e06010;animation:m 1s linear infinite alternate"></div>
    <style>@keyframes m { from { left: 0 } to { left: 1200px } }</style>`);
  return true;
}
// The frames the page presented in 5 s, a second's worth.
async function framesPerSecond(page) {
  const sequence = () => page.evaluate(() => Number(document.documentElement.dataset.frameSequence ?? 0));
  const before = await sequence();
  await delay(5000);
  return ((await sequence()) - before) / 5;
}

for (const browser of browsers) await demoTest("desktop fullscreen", { image: "desktop", timeout: 900_000, browser, server: { handle: serveSite } },
  async ({ open, server }) => {
    await mkdir(evidence, { recursive: true });
    const { page } = await open({ prompt: null, viewport: { width: 1600, height: 900 } });
    shown = page;
    await page.waitForFunction(() => __dolly.transport.graphicsActive() && document.querySelector("#display").width === 1600, null, { timeout: 120_000, polling: 100 });
    const taskbar = async () => await near(page, programs, accent) > 300 && await near(page, clock, accent) > 100;
    await until(taskbar, 240, () => "no taskbar");
    const fullscreen = async () => !await taskbar();

    // Ladybird, maximized, at the moving page.
    await page.mouse.move(...await at(page, 800, 700));
    // Its window: the taskbar's button for it comes; maximized, its home page, slopshare.dev, whose
    // ground fills the page under IceWM's title bar and Ladybird's bars.
    const tasks = [522, 0, 1078, 24], buttons = await near(page, tasks, accent);
    await page.keyboard.press("Control+Alt+b");
    await until(async () => await near(page, tasks, accent) > buttons + 150, 240, () => "Ctrl+Alt+B opened no window");
    await page.keyboard.press("Control+Alt+f");
    await until(async () => await near(page, [0, 164, 1600, 736], [0x26, 0x26, 0x26], 8) > 600_000, 240, () => "Ladybird did not show its home page");
    await delay(2000);
    await page.keyboard.press("Control+l");
    await delay(500);
    await type(page, `${server.origin}/fixture/fullscreen/moving.html\n`);
    await until(async () => await near(page, [0, 282, 1600, 200], orange) > 20_000, 120, () => "Ladybird did not show the moving page");
    const windowed = await framesPerSecond(page);

    // Ctrl+Alt+Shift+F: the window covers the taskbar, and the note says how to leave.
    await page.keyboard.press("Control+Alt+Shift+KeyF");
    await until(fullscreen, 20, () => "Ctrl+Alt+Shift+F did not make Ladybird fullscreen");
    await until(async () => await near(page, noteArea, accent) > 100, 10, () => "no note on entering fullscreen");
    await page.screenshot({ path: `${evidence}${browser}-fullscreen-note.png` });
    await delay(5000);
    assert.ok(await near(page, noteArea, accent) < 100, "the note stayed");
    const full = await framesPerSecond(page);

    // The top edge: the bar, whose press leaves fullscreen.
    await page.mouse.move(...await at(page, 800, 300));
    await page.mouse.move(...await at(page, 800, 0), { steps: 5 });
    await until(async () => await near(page, barArea, accent) > 100, 10, () => "no bar at the top edge");
    await page.screenshot({ path: `${evidence}${browser}-fullscreen-bar.png` });
    await click(page, [800, 15]);
    await until(taskbar, 20, () => "the bar's press did not leave fullscreen");

    // The chord both ways.
    await page.keyboard.press("Control+Alt+Shift+KeyF");
    await until(fullscreen, 20, () => "Ctrl+Alt+Shift+F did not make Ladybird fullscreen again");
    await page.keyboard.press("Control+Alt+Shift+KeyF");
    await until(taskbar, 20, () => "Ctrl+Alt+Shift+F did not leave fullscreen");
    await page.keyboard.press("Control+Alt+w");
    await delay(3000);

    // Mousepad, from the taskbar, the same way.
    await click(page, [280, 11]);
    await delay(8000);
    await page.keyboard.press("Control+Alt+Shift+KeyF");
    await until(fullscreen, 20, () => "Ctrl+Alt+Shift+F did not make Mousepad fullscreen");
    await page.screenshot({ path: `${evidence}${browser}-fullscreen-mousepad.png` });
    await page.keyboard.press("Control+Alt+Shift+KeyF");
    await until(taskbar, 20, () => "Mousepad stayed fullscreen");
    console.log(`desktop fullscreen ${browser}: Ladybird's moving page, ${windowed} frames a second maximized, ${full} fullscreen`);
  });
