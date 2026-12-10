// The desktop on a phone (test/browser.mjs's phone): no finger is X's until it is plain what it
// does. Two fingers apart zoom the page's view of the desktop with the pixel between them kept
// under them, and moved together pan it. A finger held on the wallpaper is the right button,
// IceWM's menu, and a tap on its first item, where the zoomed view shows it, opens Ghostty. Two
// fingers together show the whole desktop again; zoomed in on Ghostty's title bar, a drag of it
// moves the window, and zoomed in on its left border, a drag of that resizes it. The bar's Keyboard gives the phone's keyboard the focus, whose text Ghostty
// reads as a US keyboard's keys, its line break as Enter, and the bar's Ctrl with a letter as
// that chord: Ctrl+U drops a line typed before it, and the command typed after it writes a file,
// which the page's shell reads once a command typed the same way has ended the server.
// Usage: [DOLLY_BROWSER=firefox] node demos/desktop/test/desktop-phone-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, shellPrompt } from "../../browser.mjs";
import { phone, phoneContext } from "../../../test/browser.mjs";
import { closeStartBrowser } from "./gpu-desktop.mjs";

const accent = [0xf2, 0xd4, 0x5c];
// Pixels of the frame's box [x, y, width, height] near the accent.
const accentNear = (page, box) => page.evaluate(async ([[x0, y0, width, height], [r, g, b]]) => {
  const image = await __dolly.frame();
  let count = 0;
  for (let y = y0; y < y0 + height; y++) for (let x = x0; x < x0 + width; x++) {
    const i = (y * image.width + x) * 4;
    count += Math.abs(image.data[i] - r) + Math.abs(image.data[i + 1] - g) + Math.abs(image.data[i + 2] - b) < 30;
  }
  return count;
}, [box, accent]);
// The focused window's frame: the outermost rows and columns with a long run of the accent, its
// border's outer pixel (desktop-window-browser.mjs), or null.
const focusedFrame = page => page.evaluate(async ([r, g, b]) => {
  const { width, height, data } = await __dolly.frame();
  const accent = (x, y) => { const i = (y * width + x) * 4; return Math.abs(data[i] - r) + Math.abs(data[i + 1] - g) + Math.abs(data[i + 2] - b) < 12; };
  const longest = (count, sample) => { let run = 0, best = 0; for (let i = 0; i < count; i++) best = Math.max(best, run = sample(i) ? run + 1 : 0); return best; };
  const rows = [], columns = [];
  for (let y = 25; y < height; y++) if (longest(width, x => accent(x, y)) >= 250) rows.push(y);
  for (let x = 0; x < width; x++) if (longest(height - 25, y => accent(x, y + 25)) >= 150) columns.push(x);
  return rows.length && columns.length ? { left: columns[0], top: rows[0], right: columns.at(-1), bottom: rows.at(-1) } : null;
}, accent);
// The top row of a menu near a point: the first, from 60 pixels above it, with a run of 100 in the
// accent (its outline) beginning within 30 pixels of the point.
const menuTop = (page, [x0, y0]) => page.evaluate(async ([[x0, y0], [r, g, b]]) => {
  const { width, data } = await __dolly.frame();
  const accent = (x, y) => { const i = (y * width + x) * 4; return Math.abs(data[i] - r) + Math.abs(data[i + 1] - g) + Math.abs(data[i + 2] - b) < 12; };
  for (let y = y0 - 60; y < y0 + 60; y++) {
    for (let x = x0 - 30, run = 0; x < x0 + 160; x++) if ((run = accent(x, y) ? run + 1 : 0) >= 100) return y;
  }
  return null;
}, [[x0, y0], accent]);
// Where the page shows the frame's pixel [x, y] now, its view included, in CSS pixels; and the
// frame's pixel under a CSS point.
const shown = (page, [x, y]) => page.evaluate(([x, y]) => {
  const canvas = document.querySelector("#display"), box = canvas.getBoundingClientRect();
  const scale = Math.min(box.width / canvas.width, box.height / canvas.height);
  return [box.x + (box.width - canvas.width * scale) / 2 + x * scale, box.y + (box.height - canvas.height * scale) / 2 + y * scale];
}, [x, y]);
async function under(page, [x, y]) {
  const [origin, next] = [await shown(page, [0, 0]), await shown(page, [1, 0])];
  return [Math.round((x - origin[0]) / (next[0] - origin[0])), Math.round((y - origin[1]) / (next[0] - origin[0]))];
}
const zoom = page => page.evaluate(() => {
  const matrix = getComputedStyle(document.querySelector("#display")).transform;
  return matrix === "none" ? 1 : Number(matrix.slice(7).split(",")[0]);
});
async function until(condition, tries, failure) {
  for (let tried = 0; !await condition(); tried++) {
    if (tried > tries) throw new Error(await failure());
    await delay(500);
  }
}

for (const browser of browsers) await demoTest("desktop phone", { image: "desktop", timeout: 600_000, browser }, async ({ open }) => {
  const { page, run, prompt } = await open({ prompt: null, device: phoneContext(browser) });
  const { fingers, tap, press, insert } = await phone(browser, page);
  await page.waitForFunction(() => __dolly.inputTransport?.leased() && document.querySelector("#display").width === 1600,
    null, { timeout: 120_000, polling: 100 });
  // IceWM's taskbar with the first workspace's button, and the wallpaper's moon, in the accent.
  await until(async () => await accentNear(page, [0, 0, 400, 24]) > 200 && await accentNear(page, [1140, 200, 90, 90]) > 1500, 240,
    () => "no taskbar and wallpaper");
  await closeStartBrowser(page, browser, async point => tap(await shown(page, point)));
  // Fingers [a, b] moving from spread to spread around a CSS point, and by shift.
  const pinch = async (around, from, to, shift = [0, 0]) => {
    const at = (spread, part) => [[around[0] - spread / 2 + shift[0] * part, around[1] + shift[1] * part],
      [around[0] + spread / 2 + shift[0] * part, around[1] + shift[1] * part]];
    await fingers("touchStart", at(from, 0));
    for (let step = 1; step <= 10; step++) await fingers("touchMove", at(from + (to - from) * step / 10, step / 10));
    await fingers("touchEnd", at(to, 1));
    await delay(300);
  };

  // A tap on the wallpaper leaves the phone's keyboard closed and brings the bar.
  await tap(await shown(page, [1300, 700]));
  await page.waitForFunction(() => document.querySelector("#buttons")?.checkVisibility());
  assert.notEqual(await page.evaluate(() => document.activeElement.id), "keyboard");
  // Apart around pixel 1000,450, which stays under the fingers; together they pan the view.
  const middle = await shown(page, [1000, 450]);
  await pinch(middle, 60, 260);
  const kept = await shown(page, [1000, 450]);
  assert.ok(await zoom(page) > 3 && Math.hypot(kept[0] - middle[0], kept[1] - middle[1]) < 3, `zoom ${await zoom(page)}, ${middle} to ${kept}`);
  await pinch(middle, 150, 150, [-80, 0]);
  const panned = await shown(page, [1000, 450]);
  assert.ok(Math.abs(panned[0] - kept[0] + 80) < 3, `the pan moved pixel 1000,450 from ${kept} to ${panned}`);

  // A finger held on the wallpaper, left of the view's middle: IceWM's menu at it.
  const viewport = page.viewportSize(), menu = await under(page, [viewport.width * 0.3, viewport.height * 0.3]);
  assert.equal(await menuTop(page, menu), null);
  await tap(await shown(page, menu), 800);
  let top = null;
  await until(async () => (top = await menuTop(page, menu)) !== null, 20, () => "no menu at the long press");
  // Its first item, Ghostty, a line of 24 pixels below its outline, tapped where the zoomed view shows it.
  assert.equal(await focusedFrame(page), null);
  await tap(await shown(page, [menu[0] + 60, top + 14]));
  let frame = null;
  await until(async () => (frame = await focusedFrame(page)) !== null, 60, () => "the menu's Ghostty opened no window");
  await delay(3000);

  // Together: the whole desktop. Apart around a pixel of the window's frame, whose drag across
  // by dx CSS pixels then moves its sides by as many frame pixels as the view shows there, until
  // the frame is the one before with change's sides.
  async function dragFrame(pixel, dx, change) {
    await pinch([viewport.width / 2, viewport.height / 3], 260, 40);
    assert.equal(await zoom(page), 1);
    await pinch(await shown(page, pixel), 40, 130);
    const [x, y] = await shown(page, pixel), perPixel = (await shown(page, [1, 0]))[0] - (await shown(page, [0, 0]))[0];
    await fingers("touchStart", [[x, y]]);
    for (let step = 1; step <= 15; step++) {
      await fingers("touchMove", [[x + dx * step / 15, y]]);
      await delay(30);
    }
    await fingers("touchEnd", [[x + dx, y]]);
    const expected = { ...frame, ...Object.fromEntries(Object.entries(change).map(([side, sign]) => [side, frame[side] + sign * Math.round(Math.abs(dx) / perPixel)])) };
    let now = null;
    await until(async () => (now = await focusedFrame(page)) && Object.keys(expected).every(side => Math.abs(now[side] - expected[side]) <= 2),
      20, () => `the window is at ${JSON.stringify(now)}, not ${JSON.stringify(expected)}`);
    frame = now;
  }
  // Its title bar moves it right; its left border, three pixels inside it, moves that side right.
  await dragFrame([frame.left + 160, frame.top + 6 + 11], 90, { left: 1, right: 1 });
  await dragFrame([frame.left + 3, (frame.top + frame.bottom) >> 1], 60, { left: 1 });
  const moved = frame;

  // Keyboard: Ghostty reads what the phone's keyboard writes.
  await tap(await shown(page, [moved.left + 200, moved.top + 120]));
  await press("Keyboard");
  assert.equal(await page.evaluate(() => document.activeElement.id), "keyboard");
  await insert("echo not");
  await press("Ctrl");
  await insert("u");
  await insert("echo phone > /tmp/phone\n");
  await delay(1000);
  await insert("kill $(cat /tmp/.X0-pid)\n");
  await prompt(shellPrompt);
  await run("test \"$(cat /tmp/phone)\" = phone");
});
