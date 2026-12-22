// This demo's applications on the desktop's X server, each opened from amy-gui into a window of its own and
// closed (PCManFM and Mousepad, which the desktop holds: desktop-browser.mjs); and tmux, a terminal
// program, which opens in Ghostty. In Chrome: nothing here is the browser's.
// Usage: node demos/gtk-apps/test/gtk-apps-browser.mjs
import { demoTest } from "../../browser.mjs";
import { openFromAmy } from "../../desktop/test/amy-apps.mjs";
import { openDesktop } from "../../desktop/test/gpu-desktop.mjs";

// mtPaint's settings toolbar is a window of its own.
const apps = [["emacs-gtk", 1], ["netsurf", 1], ["geany", 1], ["mtpaint", 2], ["gpicview", 1], ["evince", 1], ["galculator", 1], ["tmux", 1]];
await demoTest("gtk apps", { image: "desktop", timeout: 900_000 }, async ({ open }) => {
  const { page } = await openDesktop(open, "gtk-apps");
  await openFromAmy(page, "gtk-apps", apps);
});
