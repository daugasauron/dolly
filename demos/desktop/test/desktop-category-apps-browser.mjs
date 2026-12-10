// The applications amy-gui's category view lists that run in a window of their own, each opened
// from its tile on the desktop: its install opens it (its open, once installed), it goes fullscreen
// with Ctrl+Alt+Shift+F and back, and closes with Ctrl+Alt+W; the taskbar's list of windows says
// when each window is there and gone, and the next starts only then. The terminal programs open in
// Ghostty. Ladybird and the games have tests of their own (desktop-fullscreen-browser.mjs,
// desktop-games-browser.mjs), Pi too (desktop-packages-browser.mjs). Prints each one's seconds from
// the press to its window. With DISPLAY, Chrome runs in a window with the GPU's adapter and checks
// the applications that draw through gpu@0 instead, which headless Chrome cannot give WebGPU.
// Usage: [DOLLY_BROWSER=firefox] node demos/desktop/test/desktop-category-apps-browser.mjs [PACKAGE...]
import { mkdir, readFile } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, framePoint, snapshotDisplay } from "../../browser.mjs";
import { closeStartBrowser } from "./gpu-desktop.mjs";

const evidence = new URL("../../../build/desktop-evidence/", import.meta.url).pathname;
const accent = [0xf2, 0xd4, 0x5c], normalText = [0x77, 0x73, 0x6c];
// The taskbar's program names and clock, in the accent while it shows: a fullscreen window's menu
// may be in the accent where the names were (galculator's), not also where the clock was.
const programs = [58, 3, 280, 16], clock = [1460, 3, 136, 16];
const gpu = Boolean(process.env.DISPLAY);
if (gpu && browsers[0] === "firefox") {
  console.log("skipped: needs Chrome on the GPU, which the headless Firefox here is not");
  process.exit(77);
}
// Checked, each with the windows it opens: mtPaint's settings toolbar is a window of its own.
const checked = gpu ? new Map([["photocraft", 1], ["gridcraft", 1], ["wordcraft", 1], ["deckcraft", 1]])
  : new Map([["netsurf", 1], ["nvim", 1], ["emacs-gtk", 1], ["mousepad", 1], ["geany", 1], ["tmux", 1],
    ["python", 1], ["cyndi", 1], ["ocaml", 1], ["mtpaint", 2], ["gpicview", 1], ["evince", 1], ["galculator", 1], ["pcmanfm", 1]]);
const wanted = process.argv.slice(2).length ? process.argv.slice(2) : [...checked.keys()];

// The category view as amy-gui lays it out (demos/desktop/amy-gui/amy-gui.zig, categoryView): a
// row of tiles 148 pixels apart a category, a package the catalog lacks not shown. Maximized, its
// first five rows show at the top and its last five scrolled to the end; a tile's first button
// (install, or open once installed) is at x 40 of it.
const recipe = await readFile(new URL("../Dollyfile-amy-categories", import.meta.url), "utf8");
const catalog = JSON.parse(await readFile(new URL("../../../dist/dolly-images.json", import.meta.url), "utf8"));
const listed = new Set(catalog.images.filter(({ role }) => role === "package").map(({ image }) => image));
const categories = [];
for (const line of recipe.split("FILE /usr/share/amy-categories/categories\n")[1].split("\n")) {
  if (!line.startsWith("    ")) break;
  const fields = line.trim().split(" | ");
  if (fields.length === 1) categories.push([]);
  else if (listed.has(fields[0])) categories.at(-1).push(fields[0]);
}
const tile = name => {
  const row = categories.findIndex(entries => entries.includes(name));
  if (row < 0) throw new Error(`amy-gui shows no tile for ${name}: the catalog has no ${name} package`);
  const x = 40 + 148 * categories[row].indexOf(name);
  return row < 5 ? { end: "top", at: [x, 222 + 156 * row] } : { end: "bottom", at: [x, 842 - 156 * (categories.length - 1 - row)] };
};
for (const name of wanted) tile(name);

const near = async (page, [x, y, w, h], [r, g, b], tolerance = 30) => { await snapshotDisplay(page); return page.evaluate(([x, y, w, h, r, g, b, tolerance]) => {
  const data = displaySnapshot.getContext("2d").getImageData(x, y, w, h).data;
  let count = 0;
  for (let i = 0; i < data.length; i += 4) count += Math.abs(data[i] - r) + Math.abs(data[i + 1] - g) + Math.abs(data[i + 2] - b) < tolerance;
  return count;
}, [x, y, w, h, r, g, b, tolerance]); };
// The taskbar's list of windows: a button 312 pixels wide each from x 520, its name in the accent
// when its window has the focus and grey otherwise. How many there are, and which has the focus.
const slot = k => [520 + 312 * k + 24, 4, 270, 16];
async function windows(page) {
  const list = [];
  for (let k = 0; k < 3; k++) {
    const focused = await near(page, slot(k), accent) > 30;
    if (focused || await near(page, slot(k), normalText) > 30) list.push({ k, focused });
  }
  return { count: list.length, focused: list.find(({ focused }) => focused)?.k ?? -1 };
}
// The screen's digest without the clock, which changes each minute.
const digest = async page => { await snapshotDisplay(page); return page.evaluate(() => {
  const data = displaySnapshot.getContext("2d").getImageData(0, 0, 1440, 900).data;
  let value = 0;
  for (let i = 0; i < data.length; i += 4) value = (value * 31 + data[i] + 7 * data[i + 1] + 13 * data[i + 2]) >>> 0;
  return value;
}); };
let shown = null, step = "start";
async function until(condition, tries, failure) {
  for (let tried = 0; !await condition(); tried++) {
    if (tried > tries) {
      await shown?.screenshot({ path: `${evidence}category-apps-failed.png` });
      // What the session's programs wrote, Xsdl's, IceWM's and those they started among it.
      console.log((await shown?.evaluate(() => globalThis.__dolly?.visibleTerminalText()).catch(() => "") ?? "").split("\n").slice(-20).join("\n"));
      throw new Error(`${step}: ${await failure()}`);
    }
    await delay(500);
  }
}
// The screen the same over a second, or after 20 s anyway: a window has drawn.
async function settled(page) {
  let last = await digest(page);
  for (let tried = 0; tried < 20; tried++) {
    await delay(1000);
    const now = await digest(page);
    if (now === last) return;
    last = now;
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
async function scroll(page, end) {
  await page.mouse.move(...await at(page, 1300, 600));
  for (let notch = 0; notch < 20; notch++) {
    await page.mouse.wheel(0, end === "top" ? -120 : 120);
    await delay(60);
  }
  await delay(1000);
}

for (const browser of browsers) await demoTest("desktop category apps", { image: "desktop", timeout: 3_600_000, browser,
  webgpu: gpu && "window" }, async ({ open }) => {
  await mkdir(evidence, { recursive: true });
  const { page } = await open({ prompt: null, viewport: { width: 1600, height: 900 } });
  shown = page;
  await page.waitForFunction(() => globalThis.__dolly?.transport.graphicsActive() && document.querySelector("#display").width === 1600,
    null, { timeout: 120_000, polling: 100 });
  const taskbar = async () => await near(page, programs, accent) > 300 && await near(page, clock, accent) > 100;
  await until(taskbar, 240, () => "no taskbar");
  await closeStartBrowser(page, browser);

  // amy-gui alone, maximized by its title bar's button: the window list holds it alone.
  step = "amy-gui";
  // IceWM takes its keys once it has started, which its taskbar shows sooner: a chord pressed
  // before that is lost, and pressed again once the window list stays empty.
  for (let press = 0; (await windows(page)).count === 0; press++) {
    if (press === 3) throw new Error("Ctrl+Alt+P opened no amy-gui");
    await page.mouse.move(...await at(page, 400, 700));
    await page.keyboard.press("Control+Alt+p");
    for (let tried = 0; tried < 40 && (await windows(page)).count === 0; tried++) await delay(500);
  }
  await until(async () => (await windows(page)).count === 1 && await near(page, [761 + 42, 143 + 13, 80, 18], accent) > 800, 240,
    () => "amy-gui shows no categories");
  await click(page, [1547, 132]);
  await until(async () => await near(page, [42, 58, 80, 18], accent) > 800, 40, () => "amy-gui was not maximized");

  const seconds = [];
  for (const name of wanted) {
    step = name;
    const { end, at: button } = tile(name), expected = checked.get(name) ?? 1;
    await scroll(page, end);
    const pressed = performance.now();
    await click(page, button);
    await until(async () => (await windows(page)).count === 1 + expected, 600,
      async () => `${name}'s window${expected > 1 ? "s" : ""} did not open: ${JSON.stringify(await windows(page))}`);
    seconds.push(`${name} ${((performance.now() - pressed) / 1000).toFixed(1)}`);
    await settled(page);
    if ((await windows(page)).count !== 1 + expected) {
      await page.screenshot({ path: `${evidence}category-apps-failed.png` });
      console.log((await page.evaluate(() => globalThis.__dolly?.visibleTerminalText()).catch(() => "") ?? "").split("\n").slice(-20).join("\n"));
      throw new Error(`${name}'s window closed by itself: ${JSON.stringify(await windows(page))}`);
    }
    await page.screenshot({ path: `${evidence}${browser}-category-${name}.png` });

    // Fullscreen: the window covers the taskbar; then back.
    // Its first window, the program's own, takes the focus by its button.
    if ((await windows(page)).focused !== 1) await click(page, [520 + 312 + 150, 12]);
    await until(async () => (await windows(page)).focused === 1, 20, () => `${name} has no focus`);
    await page.keyboard.press("Control+Alt+Shift+KeyF");
    await until(async () => !await taskbar(), 20, () => `Ctrl+Alt+Shift+F did not make ${name} fullscreen`);
    await settled(page);
    await page.screenshot({ path: `${evidence}${browser}-category-${name}-fullscreen.png` });
    await page.keyboard.press("Control+Alt+Shift+KeyF");
    await until(taskbar, 20, () => `${name} stayed fullscreen`);

    // Closed, window by window, each while it has the focus, until amy-gui is left alone: mtPaint
    // ends with its main window, its toolbar's with it.
    for (let closing = 0; (await windows(page)).count > 1; closing++) {
      if (closing === expected) throw new Error(`${name}'s windows did not all close: ${JSON.stringify(await windows(page))}`);
      const { count, focused } = await windows(page);
      if (focused < 1) await click(page, [520 + 312 * (count - 1) + 150, 12]);
      // A window that goes with the one closed before leaves the list while this waits.
      await until(async () => { const now = await windows(page); return now.focused >= 1 || now.count === 1; }, 20,
        () => `${name} has no focus to close`);
      if ((await windows(page)).count === 1) break;
      await page.keyboard.press("Control+Alt+w");
      await until(async () => (await windows(page)).count < count, 40,
        async () => `${name}'s window did not close: ${JSON.stringify(await windows(page))}`);
      await delay(1500);
    }
    await delay(1000);
  }
  console.log(`desktop category apps ${browser}: opened from their tiles, in a window and fullscreen, in seconds: ${seconds.join(", ")}`);
});
