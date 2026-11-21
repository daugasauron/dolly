// The desktop image: IceWM's taskbar and the wallpaper are drawn, Super+Enter
// opens Ghostty, whose shell takes the page's keys, and Super+P opens amy-gui,
// which lists the packages, finds xeyes and installs it. IceWM's menu then
// holds the application the package brought (icewm-menu-fdo writes it from
// the desktop entry, and the menu starts it), and amy-gui removes it again.
// The shell of the page reads what Ghostty's shell wrote once the server ends.
// Usage: [DOLLY_BROWSER=firefox] node demos/desktop/test/desktop-browser.mjs
import { mkdir } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, framePoint, shellPrompt, snapshotDisplay } from "../../browser.mjs";

const evidence = new URL("../../../build/desktop-evidence/", import.meta.url).pathname;
const width = 1600, height = 900;
// IceWM places Ghostty, the first window, under the taskbar's left end, and
// amy-gui where the configuration says (~/.icewm/winoptions).
const terminal = [20, 90, 760, 500], packages = { x: 760, y: 120 };
// amy-gui's search field, the column of the rows' buttons and the first row's, in its window.
const search = [packages.x + 410, packages.y + 27], column = [packages.x + 700, packages.y + 50, 115, 560];
const action = [column[0], column[1], column[2], 65];
// Pixels of the frame's box near the colour [r, g, b], within a distance of tolerance.
const near = async (page, [x, y, w, h], [r, g, b], tolerance = 12) => { await snapshotDisplay(page); return page.evaluate(([x, y, w, h, r, g, b, tolerance]) => {
  const data = displaySnapshot.getContext("2d").getImageData(x, y, w, h).data;
  let count = 0;
  for (let i = 0; i < data.length; i += 4) count += Math.abs(data[i] - r) + Math.abs(data[i + 1] - g) + Math.abs(data[i + 2] - b) < tolerance;
  return count;
}, [x, y, w, h, r, g, b, tolerance]); };
const digest = async (page, [x, y, w, h]) => { await snapshotDisplay(page); return page.evaluate(([x, y, w, h]) => {
  const data = displaySnapshot.getContext("2d").getImageData(x, y, w, h).data;
  let value = 0;
  for (let i = 0; i < data.length; i += 4) value = (value * 31 + data[i] + 7 * data[i + 1] + 13 * data[i + 2]) >>> 0;
  return value;
}, [x, y, w, h]); };
async function until(condition, tries, failure) {
  for (let tried = 0; !await condition(); tried++) {
    if (tried > tries) throw new Error(await failure());
    await delay(500);
  }
}
// Where the page shows the middle of the X frame's pixel (x, y).
const at = (page, x, y) => framePoint(page, x + 0.5, y + 0.5);
// X maps keys, not characters: a shifted character is Shift and its key.
const shifted = { ">": "Period", "$": "Digit4", "(": "Digit9", ")": "Digit0", "&": "Digit7", "|": "Backslash", "!": "Digit1" };
async function type(page, text) {
  for (const character of text) {
    if (shifted[character]) await page.keyboard.press(`Shift+${shifted[character]}`);
    else if (/[A-Z]/.test(character)) await page.keyboard.press(`Shift+Key${character}`);
    else await page.keyboard.press(character === " " ? "Space" : character === "\n" ? "Enter" : character);
  }
}
const bar = [0x16, 0x16, 0x1e], accent = [0x7a, 0xa2, 0xf7], yellow = [0xe0, 0xaf, 0x68];

for (const browser of browsers) await demoTest("desktop", { image: "desktop", timeout: 900_000, browser }, async ({ open }) => {
  await mkdir(evidence, { recursive: true });
  const started = performance.now();
  const { page, run, prompt } = await open({ prompt: null, policy: { rules: [] } });
  await page.waitForFunction(([width, height]) => __dolly.transport.graphicsActive() &&
    document.querySelector("#display").width === width && document.querySelector("#display").height === height,
  [width, height], { timeout: 120_000, polling: 100 });
  // The taskbar across the top in the theme's colour, and the wallpaper's moon under it.
  await until(async () => await near(page, [400, 2, 800, 20], bar) > 8000 && await near(page, [1100, 220, 100, 100], [0xd8, 0xdc, 0xf8], 60) > 3000,
    240, () => "no taskbar and wallpaper");
  const desktop = performance.now();
  await page.screenshot({ path: `${evidence}${browser}-desktop.png` });

  // Super+Enter: Ghostty, focused, with Slop's prompt in the palette's yellow.
  await page.mouse.move(...await at(page, 800, 700));
  await page.keyboard.press("Meta+Enter");
  const prompts = () => near(page, terminal, yellow, 30);
  await until(async () => await prompts() > 20, 240, () => "no prompt in Ghostty");
  const ghostty = performance.now();
  // Ghostty's shell answers a command with its next prompt.
  const shell = async command => {
    const before = await digest(page, terminal);
    await type(page, `clear; ${command}\n`);
    await until(async () => await digest(page, terminal) !== before && await prompts() > 20, 120, () => `no prompt after ${command}`);
    await delay(300);
  };
  await shell("test ! -e /usr/bin/xeyes && icewm-menu-fdo --no-sub-cats | grep -c xeyes > /tmp/menu-before");

  // Super+P: amy-gui lists the packages, each with its button.
  await page.keyboard.press("Meta+p");
  const buttons = () => near(page, column, accent);
  await until(async () => await buttons() > 8000, 240, () => "amy-gui lists no packages");
  const listed = performance.now();
  await page.screenshot({ path: `${evidence}${browser}-packages.png` });
  // The search leaves xeyes, the one row; its button installs it and then offers to remove it.
  await page.mouse.click(...await at(page, ...search));
  await delay(1500);
  await type(page, "xeyes");
  await until(async () => { const left = await buttons(); return left > 1000 && left < 4000; }, 60, () => "the search did not leave one package");
  await page.mouse.click(...await at(page, packages.x + 760, packages.y + 80));
  await until(async () => await near(page, action, accent) === 0, 240, () => "amy-gui did not install xeyes");
  const installed = performance.now();
  await page.screenshot({ path: `${evidence}${browser}-installed.png` });

  // The menu holds the application now: Super+Space, Applications, Utility, XEyes.
  await page.keyboard.press("Meta+Space");
  await delay(1000);
  for (const key of "aux") { await page.keyboard.press(key); await delay(1500); }
  await delay(3000);
  await page.screenshot({ path: `${evidence}${browser}-xeyes.png` });
  await page.mouse.click(...await at(page, terminal[0] + 300, terminal[1] + 300));
  await delay(1500);
  await shell("test -x /usr/bin/xeyes && icewm-menu-fdo --no-sub-cats | grep -c xeyes > /tmp/menu-after; ps | grep -c xeyes > /tmp/eyes-running");

  // amy-gui removes it: its files and its menu entry are gone.
  await page.mouse.click(...await at(page, packages.x + 760, packages.y + 80));
  await until(async () => await near(page, action, accent) > 1000, 240, () => "amy-gui did not remove xeyes");
  await page.mouse.click(...await at(page, terminal[0] + 300, terminal[1] + 300));
  await delay(1500);
  await shell("test ! -e /usr/bin/xeyes && test ! -e /usr/share/applications/xeyes.desktop && icewm-menu-fdo --no-sub-cats | grep -c xeyes > /tmp/menu-removed");
  await page.screenshot({ path: `${evidence}${browser}-removed.png` });
  console.log(`desktop ${browser}: taskbar and wallpaper ${((desktop - started) / 1000).toFixed(1)}s after navigation, ` +
    `Ghostty's prompt ${((ghostty - desktop) / 1000).toFixed(1)}s after Super+Enter, amy-gui's list ` +
    `${((listed - ghostty) / 1000).toFixed(1)}s after Super+P and a command, xeyes installed in ${((installed - listed) / 1000).toFixed(1)}s`);

  await type(page, "kill $(cat /tmp/.X0-pid)\n");
  await prompt(shellPrompt);
  await run("test \"$(cat /tmp/menu-before)\" = 0 && test \"$(cat /tmp/menu-after)\" = 1 && test \"$(cat /tmp/menu-removed)\" = 0");
  await run("test \"$(cat /tmp/eyes-running)\" -ge 1");
});
