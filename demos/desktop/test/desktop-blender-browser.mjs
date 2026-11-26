// Blender on the desktop (gpu-desktop.mjs): its tile in the package manager's Media installs it and
// opens its window on the X server, drawn by the GPU module's WebGPU backend on gpu@0 and read back
// into the window (ghost/GHOST_SystemDolly.cc). The default scene shows in its 1280x720 window;
// maximized by the desktop's Ctrl+Alt+F it draws again at the new size; restored, its title bar's
// close button closes it.
// Usage: [DOLLY_BROWSER=firefox] node demos/desktop/test/desktop-blender-browser.mjs
import { mkdir } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { accent, at, categoriesTab, changed, click, closeByTitleBar, desktop, evidence, keep, near, sleep, until,
  windowFrame } from "./gpu-desktop.mjs";

// amy-gui's tiles from the end of its categories: System's install row, and Media's two rows up.
const media = 761 + 74, mediaInstall = 143 + 572 - 2 * 156;

for (const name of browsers) await desktop(name, async page => {
  await mkdir(evidence, { recursive: true });
  await page.mouse.move(...await at(page, 400, 700));
  await page.keyboard.press("Control+Alt+p");
  await until(page, name, async () => await near(page, categoriesTab, accent) > 800, 120, "amy-gui shows no categories");
  await page.mouse.move(...await at(page, 1170, 500));
  for (let notch = 0; notch < 30; notch++) await page.mouse.wheel(0, 120);
  await sleep(2000);
  await page.screenshot({ path: `${evidence}${name}-blender-tile.png` });
  await keep(page);
  const pressed = performance.now();
  // Blender's tile is Media's second.
  await click(page, [media + 148, mediaInstall]);
  await until(page, name, async () => { const now = await changed(page); return now.pixels > 600_000 && now.colours > 100; }, 900,
    "Blender's window did not open from its tile");
  const opened = ((performance.now() - pressed) / 1000).toFixed(0);
  await sleep(10_000);
  await page.screenshot({ path: `${evidence}${name}-blender-window.png` });
  const frame = await windowFrame(page, name, "Blender");
  // Maximized, its title is at the screen's top left and it draws at the screen's size (its
  // timeline reaches the screen's bottom right); restored, its frame is back where it was.
  await page.keyboard.press("Control+Alt+f");
  await until(page, name, async () => await near(page, [0, 28, 500, 18], accent) > 150, 60, "Blender's window was not maximized");
  await until(page, name, async () => await near(page, [1300, 820, 300, 60], [61, 61, 61], 6) > 5000, 60,
    "Blender did not draw at the maximized size");
  await sleep(3000);
  await page.screenshot({ path: `${evidence}${name}-blender-maximized.png` });
  await page.keyboard.press("Control+Alt+f");
  await until(page, name, async () => (await windowFrame(page, name, "Blender, restored,").catch(() => null))?.join() === frame.join(), 60,
    "Blender's window was not restored");
  await closeByTitleBar(page, name, frame, "Blender");
  console.log(`desktop blender ${name}: opened from its tile ${opened} s after the press, its frame ${frame.join(" ")}; ` +
    `maximized and restored, then closed by its title bar`);
  console.log(`desktop blender: ${name} passed`);
});
