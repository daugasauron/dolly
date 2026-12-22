// ClassiCube on the desktop, SDL's X11 driver under the pointer's capture: opened from amy-gui with its
// textures; a click in its world takes the pointer, its view turns by the mouse's motion and stops with it;
// Ctrl+Alt+Shift+F makes it fullscreen and back while it holds the pointer, Escape ends the capture, and its
// title bar's close button closes it. In Chrome: the browsers' part of a capture is
// desktop-airtime-browser.mjs's.
// Usage: node demos/desktop/test/desktop-games-browser.mjs
import assert from "node:assert/strict";
import { demoTest } from "../../browser.mjs";
import { amyPick, amyShown, answering, at, changed, clickIn, closeByTitleBar, keep, near, openDesktop, sleep, taskbar, turned, until,
  windowFrame } from "./gpu-desktop.mjs";

const name = "chromium";
// Where IceWM centres ClassiCube's window. The game asks for the pointer as it opens, and the page's moves
// turn its view until the click captures it: the pointer waits where the click will be, so the view stays level.
const middle = [805, 450];
await demoTest("desktop games", { image: "desktop", timeout: 600_000 }, async ({ open }) => {
  const { page } = await openDesktop(open, name);
  const captured = () => page.evaluate(() => document.pointerLockElement?.id === "display");
  await page.mouse.move(...await at(page, 400, 700));
  await page.keyboard.press("Control+Alt+p");
  await until(page, name, () => amyShown(page), 120, "amy-gui shows no list");
  await sleep(1000);
  await keep(page);
  await amyPick(page, "classicube-game");
  await page.mouse.move(...await at(page, ...middle));
  // Its world with its textures has thousands of colours; without them, a few dozen flat faces.
  await until(page, name, async () => { const { pixels, colours } = await changed(page); return pixels > 250_000 && colours > 1000; }, 300,
    "ClassiCube did not open with its textures");
  // The rest of its world, drawn over the next seconds, would move under the view's measure below.
  await sleep(3000);
  const frame = await windowFrame(page, name, "ClassiCube");
  // Its errors, such as a texture it cannot open, are red.
  assert.ok(await near(page, [0, 30, 1600, 870], [0xff, 0x40, 0x40], 12) < 500, "ClassiCube shows errors");
  await clickIn(page, frame);
  await until(page, name, captured, 10, "a click in ClassiCube's world did not capture the pointer");
  // A move of 40 pixels turns the view about as far as on ClassiCube's own page (35 pixels across its 600-high
  // view), then not at all once the mouse stops. The band about its horizon, from the press's point.
  const [x, y] = [(frame[0] + frame[2]) / 2, frame[1] + 300], band = [frame[0] + 10, frame[1] + 223, frame[2] - 10, frame[1] + 423];
  const from = await answering(page, band, [x, y]);
  const turn = await turned(page, band, [from + 40, y]), after = await turned(page, band, [from + 40, y]);
  assert.ok(turn <= -12 && turn >= -60 && after === 0, `a 40-pixel move turned ClassiCube's view ${-turn} pixels, then ${-after}`);
  console.log(`desktop games: a 40-pixel move turned ClassiCube's view ${-turn} pixels`);
  await page.keyboard.press("Control+Alt+Shift+KeyF");
  await until(page, name, async () => !await taskbar(page) && (await changed(page)).pixels > 900_000, 20,
    "Ctrl+Alt+Shift+F did not make ClassiCube fullscreen while it held the pointer");
  await page.keyboard.press("Control+Alt+Shift+KeyF");
  await until(page, name, () => taskbar(page), 20, "ClassiCube stayed fullscreen");
  await sleep(1000);
  // Its pause menu lets go of the pointer, and the page's capture ends.
  await page.keyboard.press("Escape");
  await until(page, name, async () => !await captured(), 10, "Escape did not end ClassiCube's capture");
  await closeByTitleBar(page, name, await windowFrame(page, name, "ClassiCube"), "ClassiCube");
});
