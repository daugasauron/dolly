// The windowed applications amy-gui's category view lists, each on the desktop: amy installs them
// in Ghostty's shell, which then starts them one after another; each opens a window, goes
// fullscreen with Ctrl+Alt+Shift+F and back, and closes with Ctrl+Alt+W, which starts the next. Ladybird, Mousepad and
// the games have tests of their own (desktop-fullscreen-browser.mjs, desktop-games-browser.mjs).
// Usage: [DOLLY_BROWSER=firefox] node demos/desktop/test/desktop-category-apps-browser.mjs
import { mkdir } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, framePoint, snapshotDisplay } from "../../browser.mjs";

const evidence = new URL("../../../build/desktop-evidence/", import.meta.url).pathname;
const accent = [0xf2, 0xd4, 0x5c], text = [0xe8, 0xe3, 0xd7];
const programs = [58, 3, 280, 16], clock = [1460, 3, 136, 16];
// Each package, the command its desktop entry runs, and its windows: mtPaint opens its settings
// toolbar beside its main window, and IceWM's close (Ctrl+Alt+W) closes one at a time.
const applications = [["netsurf", "netsurf-gtk"], ["emacs-gtk", "emacs-gtk"], ["geany", "geany"], ["mtpaint", "mtpaint", 2],
  ["gpicview", "gpicview"], ["evince", "evince"], ["galculator", "galculator"], ["pcmanfm", "pcmanfm"]];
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
      await shown?.screenshot({ path: `${evidence}category-apps-failed.png` });
      throw new Error(await failure());
    }
    await delay(500);
  }
}
const at = (page, x, y) => framePoint(page, x + 0.5, y + 0.5);
async function type(page, text) {
  for (const character of text) await page.keyboard.press(character === " " ? "Space" : character === "\n" ? "Enter" : character);
}

for (const browser of browsers) await demoTest("desktop category apps", { image: "desktop", timeout: 1_800_000, browser }, async ({ open }) => {
  await mkdir(evidence, { recursive: true });
  const { page } = await open({ prompt: null, viewport: { width: 1600, height: 900 } });
  shown = page;
  await page.waitForFunction(() => __dolly.transport.graphicsActive() && document.querySelector("#display").width === 1600, null, { timeout: 120_000, polling: 100 });
  const taskbar = async () => await near(page, programs, accent) > 300 && await near(page, clock, accent) > 100;
  await until(taskbar, 240, () => "no taskbar");

  // Ghostty's shell installs them; its prompt's next line says when.
  await page.mouse.move(...await at(page, 800, 700));
  await page.keyboard.press("Control+Alt+Enter");
  await until(async () => await near(page, [95, 110, 400, 100], text, 30) > 50, 240, () => "no Ghostty window");
  await delay(2000);
  await type(page, `amy install ${applications.map(([name]) => name).join(" ")}; printf '\\033[48;2;1;200;90m    \\033[0m\\n'\n`);
  await until(async () => await near(page, [8, 50, 780, 560], [1, 200, 90]) > 200, 1200, () => "amy did not install them");
  // (A pause first, while Ghostty goes away and the screen is kept.)
  await type(page, `sleep 5; ${applications.map(([, command]) => command).join("; ")}\n`);
  await page.keyboard.press("Control+Alt+h");
  await delay(1500);
  await keep(page);

  const opened = [];
  for (const [name, , windows = 1] of applications) {
    await until(async () => await changed(page) > 60_000, 240, () => `${name}'s window never opened`);
    await delay(4000);
    await page.keyboard.press("Control+Alt+Shift+KeyF");
    await until(async () => !await taskbar(), 20, () => `Ctrl+Alt+Shift+F did not make ${name} fullscreen`);
    await delay(1500);
    await page.screenshot({ path: `${evidence}${browser}-category-${name}.png` });
    await page.keyboard.press("Control+Alt+Shift+KeyF");
    await until(taskbar, 20, () => `${name} stayed fullscreen`);
    for (let window = 0; window < windows; window++) {
      await page.keyboard.press("Control+Alt+w");
      await delay(1500);
    }
    await until(async () => await changed(page) < 20_000, 40, () => `${name}'s window did not close`);
    opened.push(name);
  }
  console.log(`desktop category apps ${browser}: in a window and fullscreen: ${opened.join(", ")}`);
});
