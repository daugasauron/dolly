// The desktop's package manager by category: Ctrl+Alt+P opens amy-gui on its categories, Pi's
// tile first, and the full list one click away. Pi's install opens Pi in a Ghostty window at its
// first screen: its logo, and its warning that it has no model (none is called).
// Usage: [DOLLY_BROWSER=firefox] node demos/desktop/test/desktop-packages-browser.mjs
import { mkdir } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, framePoint, snapshotDisplay } from "../../browser.mjs";

const evidence = new URL("../../../build/desktop-evidence/", import.meta.url).pathname;
const accent = [0xf2, 0xd4, 0x5c], text = [0xe8, 0xe3, 0xd7];
// Pi's logo's pink and blue, and its warnings' yellow, as Ghostty draws them.
const piPink = [0xe4, 0x8a, 0x7a], piBlue = [0x4f, 0x8e, 0xb3], piWarning = [0xbc, 0xa0, 0x29];
const screen = [0, 30, 1600, 870];
const programs = [58, 3, 280, 16], clock = [1460, 3, 136, 16];
// amy-gui's contents start here (~/.icewm/winoptions); its tabs (the chosen one in the accent), the
// first tile's install button (Pi's: Agents is the first category), the list's names.
const packages = { x: 761, y: 143 };
const categoriesTab = [packages.x + 42, packages.y + 13, 80, 18], allTab = [packages.x + 181, packages.y + 22];
const piInstall = [packages.x + 59, packages.y + 175], list = [packages.x + 10, packages.y + 110, 195, 480];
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
  await until(async () => await near(page, screen, piPink, 12) > 200 && await near(page, screen, piBlue, 12) > 200 &&
    await near(page, screen, piWarning, 12) > 1000, 600, () => "Pi's first screen never came");
  await page.screenshot({ path: `${evidence}${browser}-categories-pi.png` });
  console.log(`desktop packages ${browser}: Pi installed and at its first screen ${((performance.now() - installing) / 1000).toFixed(1)} s after the press`);
});
