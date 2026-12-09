// The desktop's package manager by category: Ctrl+Alt+P opens amy-gui on its categories, Pi's
// tile first, and the full list one click away. Pi's install (pi-dolly) opens Pi in a Ghostty window
// at its first screen in Dolly's theme, with its warning that it has no model (none is called).
// ClassiCube's install opens it with its textures (no red errors), and so does its open once it is
// installed: the owner's steps (2026-11-25).
// Usage: [DOLLY_BROWSER=firefox] node demos/desktop/test/desktop-packages-browser.mjs
import { mkdir } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, framePoint, snapshotDisplay } from "../../browser.mjs";
import { closeStartBrowser } from "./gpu-desktop.mjs";

const evidence = new URL("../../../build/desktop-evidence/", import.meta.url).pathname;
const accent = [0xf2, 0xd4, 0x5c], text = [0xe8, 0xe3, 0xd7];
// Pi's dim text in Dolly's theme (pi-dolly's), as Ghostty draws it.
const piDim = [0x77, 0x73, 0x6c];
// The screen, and its part left of amy-gui, where Pi's window shows what amy-gui's Pi tile does not.
const screen = [0, 30, 1600, 870], left = [0, 30, 755, 870];
const programs = [58, 3, 280, 16], clock = [1460, 3, 136, 16];
// amy-gui's contents start here (~/.icewm/winoptions); its tabs (the chosen one in the accent), the
// list's names, and the first tile's buttons in the first and third categories: Pi's (Agents) and
// ClassiCube's (Games, below Pi extensions), install, or open with remove beside it; a row is 156 pixels.
const packages = { x: 761, y: 143 };
const categoriesTab = [packages.x + 42, packages.y + 13, 80, 18], allTab = [packages.x + 181, packages.y + 22];
const list = [packages.x + 10, packages.y + 110, 195, 480];
const piInstall = [packages.x + 74, packages.y + 175], cubeInstall = [packages.x + 74, packages.y + 487];
const cubeOpen = [packages.x + 39, packages.y + 487];
// ClassiCube's errors, such as a texture it cannot open, are red.
const errors = [0xff, 0x40, 0x40];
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
      await shown?.screenshot({ path: `${evidence}packages-failed.png` });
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

for (const browser of browsers) await demoTest("desktop packages", { image: "desktop", timeout: 900_000, browser }, async ({ open }) => {
  await mkdir(evidence, { recursive: true });
  const { page } = await open({ prompt: null, viewport: { width: 1600, height: 900 } });
  shown = page;
  await page.waitForFunction(() => __dolly.transport.graphicsActive() && document.querySelector("#display").width === 1600, null, { timeout: 120_000, polling: 100 });
  await until(async () => await near(page, programs, accent) > 300 && await near(page, clock, accent) > 100, 240, () => "no taskbar");
  await closeStartBrowser(page, browser);

  // The categories, their names in the accent.
  await page.mouse.move(...await at(page, 400, 700));
  await page.keyboard.press("Control+Alt+p");
  await until(async () => await near(page, categoriesTab, accent) > 800, 240, () => "amy-gui shows no categories");
  await delay(3000);
  await page.screenshot({ path: `${evidence}${browser}-categories.png` });

  // The full list, one click away, and back.
  await click(page, allTab);
  await until(async () => await near(page, list, text) > 150, 60, () => "the all packages tab shows no list");
  await page.screenshot({ path: `${evidence}${browser}-categories-all.png` });
  await click(page, [packages.x + 82, packages.y + 22]);
  await until(async () => await near(page, categoriesTab, accent) > 800, 60, () => "the categories tab did not come back");

  // Pi: installed, it opens in Ghostty at its first screen.
  const installing = performance.now();
  await click(page, piInstall);
  // Its first screen in Dolly's theme: its keys, context, skills and extensions in the dim text, and
  // its name and the warning that it has no model in the accent (beyond the window's frame's).
  await until(async () => await near(page, left, piDim, 12) > 2000 && await near(page, left, accent, 12) > 3000, 600,
    () => "Pi's first screen never came");
  const piShown = await near(page, left, piDim, 12);
  await page.screenshot({ path: `${evidence}${browser}-categories-pi.png` });
  const piSeconds = ((performance.now() - installing) / 1000).toFixed(1);
  await page.keyboard.press("Control+Alt+w");
  // The wallpaper has some of that grey too: Pi's window is gone when most of its is.
  await until(async () => await near(page, left, piDim, 12) < piShown / 4, 40, () => "Pi's window did not close");

  // ClassiCube: its install opens it, its world drawn with its textures; closed, its open does again.
  const cubeShown = async what => {
    await until(async () => (await changed(page)).pixels > 250_000, 600, () => `ClassiCube did not open from its ${what}`);
    await delay(5000);
    await page.screenshot({ path: `${evidence}${browser}-categories-classicube-${what}.png` });
    if (await near(page, screen, errors, 12) > 500) throw new Error(`ClassiCube, opened from its ${what}, cannot read its textures`);
    const { colours } = await changed(page);
    if (colours < 1000) throw new Error(`ClassiCube, opened from its ${what}, draws its world in ${colours} colours: no textures`);
    textures.push(colours);
    await page.keyboard.press("Control+Alt+w");
    await until(async () => (await changed(page)).pixels < 60_000, 40, () => "ClassiCube's window did not close");
  };
  const textures = [];
  await keep(page);
  await click(page, cubeInstall);
  await delay(1500);
  await page.screenshot({ path: `${evidence}${browser}-categories-installing.png` });
  await cubeShown("install");
  await delay(2000);
  await page.screenshot({ path: `${evidence}${browser}-categories-installed.png` });
  await keep(page);
  await click(page, cubeOpen);
  await cubeShown("open");
  console.log(`desktop packages ${browser}: Pi installed and at its first screen ${piSeconds} s after the press; ClassiCube from its install and its open, its world in ${textures.join(" and ")} colours`);
});
