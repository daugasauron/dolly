// Wine inside Donna inside the desktop (the owner, 2026-11-28: its clicks did nothing): from Ghostty,
// donna run wine opens Donna's window, in which Wine's desktop shows, and a click on its Start
// button opens its Start menu.
// Usage: [DOLLY_BROWSER=firefox] node demos/desktop/test/desktop-donna-wine-browser.mjs
import { browsers } from "../../browsers.mjs";
import { click, desktop, evidence, ghostty, snapshotShown, type, until } from "./gpu-desktop.mjs";

// Donna's window opens at (598, 227) in IceWM's frame: Wine's desktop fills it, its taskbar along
// the bottom, Start at its left end.
const wineDesktop = [1100, 500], start = [634, 881], menu = [660, 720];
const pixel = async (page, [x, y]) => { await snapshotShown(page);
  return page.evaluate(([x, y]) => [...displaySnapshot.getContext("2d").getImageData(x, y, 1, 1).data].slice(0, 3).join(), [x, y]); };

for (const name of browsers) await desktop(name, async page => {
  await ghostty(page, name);
  await type(page, "amy install donna > /tmp/amy 2>&1; donna run wine > /tmp/donna.log 2>&1 &\n");
  await until(page, name, async () => await pixel(page, wineDesktop) === "58,110,165", 300, "Wine's desktop did not show in Donna's window");
  await page.screenshot({ path: `${evidence}${name}-donna-wine.png` });
  await click(page, start);
  await until(page, name, async () => await pixel(page, menu) === "212,208,200", 60, "Wine's Start menu did not open at a click");
  await page.screenshot({ path: `${evidence}${name}-donna-wine-menu.png` });
  console.log(`desktop donna wine: ${name} passed`);
});
