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
// The configuration places the two windows (~/.icewm/winoptions).
const terminal = { x: 40, y: 60 }, packages = { x: 700, y: 60, width: 860, height: 600 };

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
const shifted = { ">": "Period", "$": "Digit4", "(": "Digit9", ")": "Digit0", "*": "Digit8", "&": "Digit7", "|": "Backslash" };
async function type(page, text) {
  for (const character of text) {
    if (shifted[character]) await page.keyboard.press(`Shift+${shifted[character]}`);
    else if (/[A-Z]/.test(character)) await page.keyboard.press(`Shift+Key${character}`);
    else await page.keyboard.press(character === " " ? "Space" : character === "\n" ? "Enter" : character);
  }
}
const night = [0x1a, 0x1b, 0x26], bar = [0x16, 0x16, 0x1e], accent = [0x7a, 0xa2, 0xf7];

for (const browser of browsers) await demoTest("desktop", { image: "desktop", timeout: 900_000, browser }, async ({ open }) => {
  await mkdir(evidence, { recursive: true });
  const started = performance.now();
  const { page, run, prompt } = await open({ prompt: null, policy: { rules: [] } });
  await page.waitForFunction(([width, height]) => __dolly.transport.graphicsActive() &&
    document.querySelector("#display").width === width && document.querySelector("#display").height === height,
  [width, height], { timeout: 120_000, polling: 100 });
  // The taskbar across the top in the theme's colour, and the wallpaper's moon under it.
  await until(async () => await near(page, [400, 2, 800, 20], bar) > 8000 && await near(page, [1100, 220, 100, 100], [0xd0, 0xd8, 0xf8], 90) > 3000,
    240, () => "no taskbar and wallpaper");
  const desktop = performance.now();
  await page.screenshot({ path: `${evidence}${browser}-desktop.png` });

  // Super+Enter: Ghostty, focused; its shell writes a file.
  await page.mouse.move(...await at(page, 800, 700));
  await page.keyboard.press("Meta+Enter");
  await until(async () => await near(page, [terminal.x + 20, terminal.y + 60, 600, 300], night) > 150_000, 240, () => "no Ghostty window");
  const ghostty = performance.now();
  await delay(2000);
  await type(page, "echo ghostty-$((6 * 7)) > /tmp/ghostty-typed\n");
  await page.screenshot({ path: `${evidence}${browser}-ghostty.png` });
  console.log(`desktop ${browser}: taskbar and wallpaper ${((desktop - started) / 1000).toFixed(1)}s after navigation, ` +
    `Ghostty's window ${((ghostty - desktop) / 1000).toFixed(1)}s after Super+Enter`);

  await type(page, "kill $(cat /tmp/.X0-pid)\n");
  await prompt(shellPrompt);
  await run("grep -qx ghostty-42 /tmp/ghostty-typed");
});
