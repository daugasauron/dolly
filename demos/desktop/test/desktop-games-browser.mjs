// The desktop's Games: amy installs ClassiCube and Seven Kingdoms in Ghostty's shell, and each opens
// as an X window (SDL's X11 driver, one build with Dolly's), goes fullscreen with Ctrl+Alt+Shift+F
// and back. ClassiCube holds the pointer (a click in its world grabs it) while the chord works.
// The frames the page presented each second, in the window and fullscreen, are printed.
// Usage: [DOLLY_BROWSER=firefox] node demos/desktop/test/desktop-games-browser.mjs
import { mkdir } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, framePoint, snapshotDisplay } from "../../browser.mjs";

const evidence = new URL("../../../build/desktop-evidence/", import.meta.url).pathname;
// ClassiCube's hotbar is white, as nothing else on the desktop is (its world differs each start).
const accent = [0xf2, 0xd4, 0x5c], hotbar = [0xff, 0xff, 0xff], text = [0xe8, 0xe3, 0xd7];
const programs = [58, 3, 280, 16], clock = [1460, 3, 136, 16], screen = [0, 30, 1600, 870];
const near = async (page, [x, y, w, h], [r, g, b], tolerance = 30) => { await snapshotDisplay(page); return page.evaluate(([x, y, w, h, r, g, b, tolerance]) => {
  const data = displaySnapshot.getContext("2d").getImageData(x, y, w, h).data;
  let count = 0;
  for (let i = 0; i < data.length; i += 4) count += Math.abs(data[i] - r) + Math.abs(data[i + 1] - g) + Math.abs(data[i + 2] - b) < tolerance;
  return count;
}, [x, y, w, h, r, g, b, tolerance]); };
// The screen's pixels kept, and how many differ from them now.
const keep = async page => { await snapshotDisplay(page); await page.evaluate(() => { window.kept = displaySnapshot.getContext("2d").getImageData(0, 0, 1600, 900).data; }); };
const changed = async page => { await snapshotDisplay(page); return page.evaluate(() => {
  const data = displaySnapshot.getContext("2d").getImageData(0, 0, 1600, 900).data;
  let count = 0;
  for (let i = 0; i < data.length; i += 4) count += Math.abs(data[i] - kept[i]) + Math.abs(data[i + 1] - kept[i + 1]) + Math.abs(data[i + 2] - kept[i + 2]) > 40;
  return count;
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
  const fullscreen = async () => !await taskbar();
  const report = [];

  // Ghostty's shell installs both.
  await page.mouse.move(...await at(page, 800, 700));
  await page.keyboard.press("Control+Alt+Enter");
  await until(async () => await near(page, [95, 110, 400, 100], text, 30) > 50, 240, () => "no Ghostty window");
  await delay(2000);
  await type(page, "amy install classicube-game seven-kingdoms && classicube --singleplayer\n");

  // ClassiCube: its world and hotbar, then a click in its world (which takes the pointer), the chord both ways.
  await until(async () => await near(page, screen, hotbar, 6) > 8000, 600, () => "ClassiCube's world never showed");
  await delay(3000);
  await page.screenshot({ path: `${evidence}${browser}-games-classicube.png` });
  const cubeWindow = await framesPerSecond(page);
  await click(page, [800, 450]);
  await delay(1000);
  await page.keyboard.press("Control+Alt+Shift+KeyF");
  await until(fullscreen, 20, () => "Ctrl+Alt+Shift+F did not make ClassiCube fullscreen while it held the pointer");
  await until(async () => await near(page, [0, 0, 1600, 900], hotbar, 6) > 8000, 20, () => "ClassiCube's hotbar is gone fullscreen");
  await page.screenshot({ path: `${evidence}${browser}-games-classicube-fullscreen.png` });
  const cubeFull = await framesPerSecond(page);
  await page.keyboard.press("Control+Alt+Shift+KeyF");
  await until(taskbar, 20, () => "ClassiCube stayed fullscreen");
  report.push(`ClassiCube ${cubeWindow} frames a second in its window, ${cubeFull} fullscreen`);
  await page.keyboard.press("Control+Alt+w");
  await until(async () => await near(page, screen, hotbar, 6) < 2000, 40, () => "ClassiCube's window did not close");

  // Seven Kingdoms, from the same shell: a window that changes the screen, the chord both ways.
  await keep(page);
  await page.keyboard.press("Control+Alt+Enter");
  await until(async () => await changed(page) > 20_000, 60, () => "no second Ghostty");
  await delay(2000);
  await keep(page);
  await type(page, "seven-kingdoms -win\n");
  await until(async () => await changed(page) > 200_000, 600, () => "Seven Kingdoms never showed");
  await delay(5000);
  await page.screenshot({ path: `${evidence}${browser}-games-seven-kingdoms.png` });
  const kingdomsWindow = await framesPerSecond(page);
  await page.keyboard.press("Control+Alt+Shift+KeyF");
  await until(fullscreen, 20, () => "Ctrl+Alt+Shift+F did not make Seven Kingdoms fullscreen");
  await page.screenshot({ path: `${evidence}${browser}-games-seven-kingdoms-fullscreen.png` });
  const kingdomsFull = await framesPerSecond(page);
  await page.keyboard.press("Control+Alt+Shift+KeyF");
  await until(taskbar, 20, () => "Seven Kingdoms stayed fullscreen");
  report.push(`Seven Kingdoms ${kingdomsWindow} in its window, ${kingdomsFull} fullscreen`);
  console.log(`desktop games ${browser}: ${report.join("; ")}`);
});
