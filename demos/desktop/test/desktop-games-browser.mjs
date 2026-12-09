// The desktop's Games, as the owner plays them (2026-11-26). ClassiCube, opened from its tile in
// amy-gui, takes the pointer as its world loads, yet its window is wholly on the screen and its title
// bar's close button closes it. Opened again, a click in its world takes the pointer, its view turns
// by the mouse's motion and stops with it, Ctrl+Alt+Shift+F makes it fullscreen and back, Escape
// ends the capture, and the close button still closes it; the desktop's keys work after.
// Seven Kingdoms, installed in Ghostty's shell (SDL's X11 driver, one build with Dolly's), the same:
// a click in it, the chord both ways, its close button. The frames the page presented each second,
// in the window and fullscreen, are printed.
// Usage: [DOLLY_BROWSER=firefox] node demos/desktop/test/desktop-games-browser.mjs
import { mkdir } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, framePoint, snapshotDisplay } from "../../browser.mjs";
import { categoryRow } from "./gpu-desktop.mjs";
import { clickIn, closeByTitleBar, closeStartBrowser, turned, windowFrame } from "./gpu-desktop.mjs";

const evidence = new URL("../../../build/desktop-evidence/", import.meta.url).pathname;
// ClassiCube's errors, such as a texture it cannot open, are red.
const accent = [0xf2, 0xd4, 0x5c], errors = [0xff, 0x40, 0x40], text = [0xe8, 0xe3, 0xd7];
const programs = [58, 3, 280, 16], clock = [1460, 3, 136, 16], screen = [0, 30, 1600, 870];
// amy-gui's contents start here (~/.icewm/winoptions); its categories tab, and the first tile's
// buttons in the Games category (its row: categoryRow): install, or open once installed.
const packages = { x: 761, y: 143 };
const categoriesTab = [packages.x + 42, packages.y + 13, 80, 18];
const gamesRow = packages.y + 175 + categoryRow("Games") * 156;
const cubeInstall = [packages.x + 74, gamesRow], cubeOpen = [packages.x + 39, gamesRow];
const near = async (page, [x, y, w, h], [r, g, b], tolerance = 30) => { await snapshotDisplay(page); return page.evaluate(([x, y, w, h, r, g, b, tolerance]) => {
  const data = displaySnapshot.getContext("2d").getImageData(x, y, w, h).data;
  let count = 0;
  for (let i = 0; i < data.length; i += 4) count += Math.abs(data[i] - r) + Math.abs(data[i + 1] - g) + Math.abs(data[i + 2] - b) < tolerance;
  return count;
}, [x, y, w, h, r, g, b, tolerance]); };
// The screen kept before a window opens, and what differs from it now: how many pixels, and in
// how many colours. ClassiCube's world drawn with its textures has thousands of colours; without
// them, a few dozen flat faces.
const keep = async page => { await snapshotDisplay(page); await page.evaluate(() => { window.kept = displaySnapshot.getContext("2d").getImageData(0, 0, 1600, 900).data; }); };
const changed = async page => { await snapshotDisplay(page); return page.evaluate(() => {
  const data = displaySnapshot.getContext("2d").getImageData(0, 0, 1600, 900).data, colours = new Set();
  let pixels = 0;
  for (let i = 0; i < data.length; i += 4) {
    if (Math.abs(data[i] - kept[i]) + Math.abs(data[i + 1] - kept[i + 1]) + Math.abs(data[i + 2] - kept[i + 2]) <= 40) continue;
    pixels++;
    colours.add(data[i] << 16 | data[i + 1] << 8 | data[i + 2]);
  }
  return { pixels, colours: colours.size };
}); };
let shown = null;
async function until(condition, tries, failure) {
  for (let tried = 0; !await condition(); tried++) {
    if (tried > tries) {
      await shown?.screenshot({ path: `${evidence}games-failed.png` });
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
async function type(page, text) {
  for (const character of text) await page.keyboard.press(character === " " ? "Space" : character === "\n" ? "Enter" : character === "&" ? "Shift+Digit7" : character);
}
async function framesPerSecond(page) {
  const sequence = () => page.evaluate(() => Number(document.documentElement.dataset.frameSequence ?? 0));
  const before = await sequence();
  await delay(5000);
  return ((await sequence()) - before) / 5;
}
for (const browser of browsers) await demoTest("desktop games", { image: "desktop", timeout: 1_200_000, browser }, async ({ open }) => {
  await mkdir(evidence, { recursive: true });
  const { page } = await open({ prompt: null, viewport: { width: 1600, height: 900 } });
  shown = page;
  await page.waitForFunction(() => __dolly.transport.graphicsActive() && document.querySelector("#display").width === 1600, null, { timeout: 120_000, polling: 100 });
  const taskbar = async () => await near(page, programs, accent) > 300 && await near(page, clock, accent) > 100;
  await until(taskbar, 240, () => "no taskbar");
  await closeStartBrowser(page, browser);
  const fullscreen = async () => !await taskbar();
  const report = [];

  // ClassiCube from its tile, as the owner opened it.
  await page.mouse.move(...await at(page, 400, 700));
  await page.keyboard.press("Control+Alt+p");
  await until(async () => await near(page, categoriesTab, accent) > 800, 240, () => "amy-gui shows no categories");
  await delay(2000);
  await keep(page);
  const cubeShown = async what => {
    await until(async () => (await changed(page)).pixels > 250_000, 600, () => `ClassiCube did not open from its ${what}`);
    await delay(5000);
    await page.screenshot({ path: `${evidence}${browser}-games-classicube-${what}.png` });
    if (await near(page, screen, errors, 12) > 500) throw new Error("ClassiCube cannot read its textures");
    const { colours } = await changed(page);
    if (colours < 1000) throw new Error(`ClassiCube draws its world in ${colours} colours: no textures`);
    return windowFrame(page, browser, "ClassiCube");
  };
  await click(page, cubeInstall);
  await closeByTitleBar(page, browser, await cubeShown("install"), "ClassiCube, as it opened from its tile");

  // Opened again: a click in its world takes the pointer, the chord both ways, the close button.
  await click(page, cubeOpen);
  const cube = await cubeShown("open");
  const cubeWindow = await framesPerSecond(page);
  await clickIn(page, cube);
  await delay(1000);
  // The owner's spin (2026-11-26): the click captures the page's pointer, and a move of 40 pixels
  // turns the view about as far as on ClassiCube's own page (35 pixels across its 600-high view),
  // then not at all once the mouse stops. The band about its horizon, from the press's point.
  await until(() => page.evaluate(() => document.pointerLockElement?.id === "display"), 10,
    () => "a click in ClassiCube's world did not capture the pointer");
  const [x, y] = [(cube[0] + cube[2]) / 2, cube[1] + 300], band = [cube[0] + 10, cube[1] + 223, cube[2] - 10, cube[1] + 423];
  // Firefox's first motion under a new pointer lock is the pointer's jump to its centre.
  await turned(page, band, [x + 2, y]);
  const turn = await turned(page, band, [x + 42, y]), after = await turned(page, band, [x + 42, y]);
  if (turn > -12 || turn < -60 || after) throw new Error(`a 40-pixel move turned ClassiCube's view ${-turn} pixels, then ${-after}`);
  report.push(`ClassiCube's view turned ${-turn} pixels by a 40-pixel move`);
  await page.keyboard.press("Control+Alt+Shift+KeyF");
  await until(fullscreen, 20, () => "Ctrl+Alt+Shift+F did not make ClassiCube fullscreen while it held the pointer");
  await until(async () => (await changed(page)).pixels > 900_000, 20, () => "ClassiCube does not fill the screen");
  await page.screenshot({ path: `${evidence}${browser}-games-classicube-fullscreen.png` });
  const cubeFull = await framesPerSecond(page);
  await page.keyboard.press("Control+Alt+Shift+KeyF");
  await until(taskbar, 20, () => "ClassiCube stayed fullscreen");
  await delay(1000);
  // Escape, as the owner leaves a game: its pause menu lets go of the pointer, and the page's
  // capture ends; while it held, the pointer the press would aim with was the game's.
  await page.keyboard.press("Escape");
  await until(() => page.evaluate(() => document.pointerLockElement === null), 10, () => "Escape did not end ClassiCube's capture");
  await closeByTitleBar(page, browser, await windowFrame(page, browser, "ClassiCube"), "ClassiCube, after a click in its world");
  report.push(`ClassiCube ${cubeWindow} frames a second in its window, ${cubeFull} fullscreen`);

  // The desktop's keys after it: amy-gui closed, Ghostty opened, whose shell installs Seven Kingdoms.
  await page.keyboard.press("Control+Alt+w");
  await delay(2000);
  await keep(page);
  await page.mouse.move(...await at(page, 800, 700));
  await page.keyboard.press("Control+Alt+Enter");
  await until(async () => await near(page, [95, 110, 400, 100], text, 30) > 50, 240, () => "no Ghostty window after ClassiCube");
  await delay(2000);
  await keep(page);
  await type(page, "amy install seven-kingdoms && seven-kingdoms -win\n");
  await until(async () => (await changed(page)).pixels > 200_000, 600, () => "Seven Kingdoms never showed");
  await delay(5000);
  await page.screenshot({ path: `${evidence}${browser}-games-seven-kingdoms.png` });
  const kingdoms = await windowFrame(page, browser, "Seven Kingdoms");
  const kingdomsWindow = await framesPerSecond(page);
  await clickIn(page, kingdoms);
  await delay(1000);
  await page.keyboard.press("Control+Alt+Shift+KeyF");
  await until(fullscreen, 20, () => "Ctrl+Alt+Shift+F did not make Seven Kingdoms fullscreen");
  await page.screenshot({ path: `${evidence}${browser}-games-seven-kingdoms-fullscreen.png` });
  const kingdomsFull = await framesPerSecond(page);
  await page.keyboard.press("Control+Alt+Shift+KeyF");
  await until(taskbar, 20, () => "Seven Kingdoms stayed fullscreen");
  await delay(1000);
  await closeByTitleBar(page, browser, await windowFrame(page, browser, "Seven Kingdoms"), "Seven Kingdoms");
  report.push(`Seven Kingdoms ${kingdomsWindow} in its window, ${kingdomsFull} fullscreen`);
  console.log(`desktop games ${browser}: ${report.join("; ")}`);
});
