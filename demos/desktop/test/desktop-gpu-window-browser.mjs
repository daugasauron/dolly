// gpu@0's frames in an X window on the desktop (gpu-desktop.mjs): amy installs gpu-window in
// Ghostty, whose 1280x720 window shows a colour that changes each frame. libdolly-gpu opens its
// surface offscreen, reads each frame back (READ of handle 0) and SDL's x11 driver puts it in the
// window; nothing of it reaches the page but through X. Fullscreen (Ctrl+Alt+Shift+F), its window
// covers the screen with nothing over it, and the page shows its frames itself (gpu@0's SHOW), with no
// read-back. The bar at the top edge, a window over it, brings the read-back back while it is open, and
// the chord again the X window, which closed ends the program.
// Usage: [DOLLY_BROWSER=firefox] node demos/desktop/test/desktop-gpu-window-browser.mjs
import { browsers } from "../../browsers.mjs";
import { at, changed, desktop, ghostty, gpuBoxShown, gpuFrames, keep, sleep, taskbar, type, until } from "./gpu-desktop.mjs";

for (const name of browsers) await desktop(name, async page => {
  // Its colour changes frame to frame: the window differs from itself. Looked at until it does: Firefox's
  // screenshot, loaded, may lack the display's frame (desktop-clipboard, 16 December).
  const windowChanges = async failure => {
    await keep(page);
    await until(page, name, async () => (await changed(page)).pixels > 600_000, 10, failure);
  };
  await ghostty(page, name);
  await keep(page);
  await type(page, "amy install gpu-window > /tmp/amy 2>&1; gpu-window 120 > /tmp/gpu-window 2>&1 &\n");
  await until(page, name, async () => (await changed(page)).pixels > 600_000, 300, "gpu-window's X window shows");
  await windowChanges("the window's frames change");

  // Fullscreen: shown by the page once fullscreen-bar's note (4 s) is gone; the bar at the top edge
  // hides it while it is open; the chord leaves fullscreen and the X window has the frames again.
  const shown = () => gpuBoxShown(page);
  await page.keyboard.press("Control+Alt+Shift+KeyF");
  await until(page, name, shown, 20, "the page did not show gpu-window's frames fullscreen");
  const drawn = await gpuFrames(page);
  await until(page, name, async () => await gpuFrames(page) > drawn + 10, 10, "gpu@0 drew no frames fullscreen");
  await page.mouse.move(...await at(page, 800, 300));
  await page.mouse.move(...await at(page, 800, 0), { steps: 5 });
  await until(page, name, async () => !await shown(), 10, "the bar at the top edge left gpu-window shown");
  await page.mouse.move(...await at(page, 800, 450), { steps: 5 });
  await until(page, name, shown, 20, "gpu-window was not shown again once the bar went");
  await page.keyboard.press("Control+Alt+Shift+KeyF");
  await until(page, name, async () => !await shown() && await taskbar(page), 20, "gpu-window stayed shown after fullscreen");
  await windowChanges("the X window's frames change again");
  await page.keyboard.press("Control+Alt+w");
  await until(page, name, async () => { const last = await gpuFrames(page); await sleep(1000); return await gpuFrames(page) === last; }, 30,
    "gpu-window drew on after its window was closed");
  console.log(`desktop gpu-window: ${name} passed`);
});
