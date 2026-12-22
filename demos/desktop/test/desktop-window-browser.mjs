// A window on the desktop, Ghostty's: IceWM's border around it is six pixels (the theme's
// BorderSizeX and Y): the pointer is a resize arrow on its outermost and its innermost, and the window's
// own a pixel further in, on an edge each way and a corner. A drag that starts three pixels inside the
// frame, outside the one pixel the border was, resizes the window by an edge and by a corner; a drag at its
// first column is Ghostty's, and a drag of its title bar moves it. Ctrl+Alt+Shift+F makes it fullscreen,
// over the taskbar too, and fullscreen-bar's note says how to leave: the pointer at the top edge brings
// the bar, whose press leaves, as the chord does. AltGr+W as a browser on Windows
// reports it (a ControlLeft keydown, then Ctrl, Alt and AltGraph) types in it, and Ctrl+Alt+W
// closes it. The shell of the page reads what Ghostty's shell wrote once the server ends.
// Usage: [DOLLY_BROWSER=firefox] node demos/desktop/test/desktop-window-browser.mjs
import assert from "node:assert/strict";
import { mkdir } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, framePoint, shellPrompt, snapshotDisplay } from "../../browser.mjs";
import { closeStartBrowser } from "./gpu-desktop.mjs";

const evidence = new URL("../../../build/desktop-evidence/", import.meta.url).pathname;
const accent = [0xf2, 0xd4, 0x5c], text = [0xe8, 0xe3, 0xd7], border = 6;
// The taskbar's buttons' names and its clock, in the accent while it shows; fullscreen-bar's note under the
// screen's top, and its bar at the edge, both right of what Ghostty has in the accent there.
const programs = [58, 3, 280, 16], clock = [1460, 3, 136, 16], note = [400, 30, 900, 50], bar = [400, 0, 900, 30];
// Pixels of the frame's box near the colour [r, g, b].
const near = async (page, [x, y, w, h], [r, g, b]) => { await snapshotDisplay(page); return page.evaluate(([x, y, w, h, r, g, b]) => {
  const data = displaySnapshot.getContext("2d").getImageData(x, y, w, h).data;
  let count = 0;
  for (let i = 0; i < data.length; i += 4) count += Math.abs(data[i] - r) + Math.abs(data[i + 1] - g) + Math.abs(data[i + 2] - b) < 30;
  return count;
}, [x, y, w, h, r, g, b]); };
// The focused window's frame: the outermost rows and columns with a long run of the accent, its
// border's outer pixel, or null.
const focusedFrame = async page => { await snapshotDisplay(page); return page.evaluate(([r, g, b]) => {
  const { width, height } = displaySnapshot, data = displaySnapshot.getContext("2d").getImageData(0, 0, width, height).data;
  const accent = (x, y) => { const i = (y * width + x) * 4; return Math.abs(data[i] - r) + Math.abs(data[i + 1] - g) + Math.abs(data[i + 2] - b) < 12; };
  const longest = (count, sample) => { let run = 0, best = 0; for (let i = 0; i < count; i++) best = Math.max(best, run = sample(i) ? run + 1 : 0); return best; };
  const rows = [], columns = [];
  for (let y = 25; y < height; y++) if (longest(width, x => accent(x, y)) >= 250) rows.push(y);
  for (let x = 0; x < width; x++) if (longest(height - 25, y => accent(x, y + 25)) >= 150) columns.push(x);
  return rows.length && columns.length ? { left: columns[0], top: rows[0], right: columns.at(-1), bottom: rows.at(-1) } : null;
}, accent); };
let shown = null;
async function until(condition, tries, failure) {
  for (let tried = 0; !await condition(); tried++) {
    if (tried > tries) {
      await shown?.screenshot({ path: `${evidence}window-failed.png` });
      throw new Error(await failure());
    }
    await delay(500);
  }
}
// The page rounds the pointer's position to the nearest pixel of the frame.
const at = (page, x, y) => framePoint(page, x, y);
// The page's cursor once the pointer rests at a pixel, the shape X gives it there: looked at again
// for a while until it is the one expected.
async function cursorAt(page, [x, y], expected) {
  await page.mouse.move(...await at(page, x, y));
  await delay(250);
  let cursor;
  for (let tries = 0; (cursor = await page.evaluate(() => getComputedStyle(document.querySelector("#display")).cursor)) !== expected &&
    tries < 20; tries++) await delay(100);
  return cursor;
}
// A hand's drag: a press, a move in steps and a release, each a moment apart.
async function drag(page, [x, y], [dx, dy]) {
  await page.mouse.move(...await at(page, x, y));
  await delay(400);
  await page.mouse.down();
  await delay(150);
  for (let step = 1; step <= 10; step++) {
    await page.mouse.move(...await at(page, x + dx * step / 10, y + dy * step / 10));
    await delay(40);
  }
  await delay(200);
  await page.mouse.up();
}
// The frame, once it is the one before with change's sides.
async function framed(page, before, change, what) {
  const expected = { ...before, ...change };
  let frame;
  await until(async () => JSON.stringify(frame = await focusedFrame(page)) === JSON.stringify(expected), 20,
    () => `${what}: the frame is ${JSON.stringify(frame)}, not ${JSON.stringify(expected)}`);
  return frame;
}
// X maps keys, not characters: a shifted character is Shift and its key.
const shifted = { ">": "Period", "$": "Digit4", "(": "Digit9", ")": "Digit0" };
async function type(page, characters) {
  for (const character of characters) {
    if (shifted[character]) await page.keyboard.press(`Shift+${shifted[character]}`);
    else if (/[A-Z]/.test(character)) await page.keyboard.press(`Shift+Key${character}`);
    else await page.keyboard.press(character === " " ? "Space" : character === "\n" ? "Enter" : character);
  }
}
// A key event as a browser on Windows sends it, with AltGr's modifiers.
const send = (page, type, init) => page.evaluate(([type, init]) =>
  document.body.dispatchEvent(new KeyboardEvent(type, { bubbles: true, cancelable: true, ...init })), [type, init]);
const altGr = { ctrlKey: true, altKey: true, modifierAltGraph: true };
// Ghostty's window, opened by its keys: IceWM takes them once it has started, which its taskbar
// shows sooner, so they are pressed again while no window comes.
async function ghostty(page) {
  let frame = null;
  for (let press = 0; !frame; press++) {
    if (press === 3) throw new Error("Ctrl+Alt+Enter opened no Ghostty");
    await page.mouse.move(...await at(page, 1300, 700));
    await page.keyboard.press("Control+Alt+Enter");
    for (let tried = 0; tried < 40 && !(frame = await focusedFrame(page)); tried++) await delay(500);
  }
  await until(async () => await near(page, [frame.left, frame.top, frame.right - frame.left, 200], text) > 50, 60,
    () => "Ghostty's shell showed no prompt");
  await delay(1000);
  return focusedFrame(page);
}

for (const browser of browsers) await demoTest("desktop window", { image: "desktop", timeout: 600_000, browser },
  async ({ open }) => {
  await mkdir(evidence, { recursive: true });
  const { page, run, prompt } = await open({ prompt: null, viewport: { width: 1600, height: 900 } });
  shown = page;
  await page.waitForFunction(() => __dolly.transport.graphicsActive() && document.querySelector("#display").width === 1600,
    null, { timeout: 120_000, polling: 100 });
  const taskbar = async () => await near(page, programs, accent) > 300 && await near(page, clock, accent) > 100;
  await until(taskbar, 240, () => "no taskbar");
  await closeStartBrowser(page, browser);
  let frame = await ghostty(page);
  // Its title bar moves it into the middle of the screen.
  await drag(page, [frame.left + 120, frame.top + border + 11], [300, 150]);
  frame = await framed(page, frame, { left: frame.left + 300, top: frame.top + 150, right: frame.right + 300, bottom: frame.bottom + 150 },
    "a drag of the title bar");
  // The pointer a pixel outside the frame, on the border's first and last pixel, and a pixel inside it.
  const { left, top, right, bottom } = frame, middleX = (left + right) >> 1, middleY = (top + bottom) >> 1;
  const sides = [["left edge", [-1, 0], [left, middleY], "ew-resize", "text"], ["top edge", [0, -1], [middleX, top], "ns-resize", "default"],
    ["bottom right corner", [1, 1], [right, bottom], "nwse-resize", "text"]];
  for (const [side, [outX, outY], [x, y], arrow, inside] of sides) {
    const shapes = [];
    for (const [depth, shape] of [[-1, "default"], [0, arrow], [border - 1, arrow], [border, inside]])
      shapes.push(await cursorAt(page, [x - outX * depth, y - outY * depth], shape));
    assert.deepEqual(shapes, ["default", arrow, arrow, inside], `the pointer across the ${side}`);
  }
  await page.screenshot({ path: `${evidence}${browser}-window-frame.png` });
  // Drags three pixels in from an edge and a corner, outside the one pixel the border was:
  // the window follows them.
  const depth = 3;
  await drag(page, [frame.left + depth, middleY], [-60, 0]);
  frame = await framed(page, frame, { left: frame.left - 60 }, "the left edge");
  await drag(page, [frame.right - depth, frame.bottom - depth], [-40, -30]);
  frame = await framed(page, frame, { right: frame.right - 40, bottom: frame.bottom - 30 }, "the bottom right corner");
  // A drag from Ghostty's first column is Ghostty's: the frame stays.
  await drag(page, [frame.left + border, middleY], [-60, 0]);
  await delay(1500);
  assert.deepEqual(await focusedFrame(page), frame, "a drag in Ghostty's window resized it");
  await page.screenshot({ path: `${evidence}${browser}-window-resized.png` });

  // Fullscreen by the chord, the note a while and then gone; left by the bar, and by the chord.
  const fullscreen = async () => !await taskbar();
  const enter = async () => {
    await page.keyboard.press("Control+Alt+Shift+KeyF");
    await until(fullscreen, 20, () => "Ctrl+Alt+Shift+F did not make Ghostty fullscreen");
  };
  await enter();
  await until(async () => await near(page, note, accent) > 100, 10, () => "no note on entering fullscreen");
  await until(async () => await near(page, note, accent) < 100 && await near(page, bar, accent) < 100, 20, () => "the note stayed");
  await page.mouse.move(...await at(page, 800, 300));
  await page.mouse.move(...await at(page, 800, 0), { steps: 5 });
  await until(async () => await near(page, bar, accent) > 100, 10, () => "no bar at the top edge");
  await page.screenshot({ path: `${evidence}${browser}-fullscreen-bar.png` });
  await page.mouse.move(...await at(page, 800, 15));
  await delay(400);
  await page.mouse.down();
  await delay(120);
  await page.mouse.up();
  await until(taskbar, 20, () => "the bar's press did not leave fullscreen");
  await enter();
  await page.keyboard.press("Control+Alt+Shift+KeyF");
  await until(taskbar, 20, () => "Ctrl+Alt+Shift+F did not leave fullscreen");
  frame = await framed(page, frame, {}, "back from fullscreen");

  // AltGr+W between "echo " and "w > /tmp/altgr": the window stays.
  await type(page, "echo ");
  await send(page, "keydown", { key: "Control", code: "ControlLeft", ctrlKey: true });
  await send(page, "keydown", { key: "AltGraph", code: "AltRight", ...altGr });
  await delay(100);
  await send(page, "keydown", { key: "w", code: "KeyW", ...altGr });
  await delay(100);
  await send(page, "keyup", { key: "w", code: "KeyW", ...altGr });
  await send(page, "keyup", { key: "AltGraph", code: "AltRight", ctrlKey: true });
  await send(page, "keyup", { key: "Control", code: "ControlLeft" });
  await delay(1500);
  assert.deepEqual(await focusedFrame(page), frame, "AltGr+W closed Ghostty's window");
  await type(page, "w > /tmp/altgr\n");
  await delay(1000);
  await page.keyboard.press("Control+Alt+w");
  await until(async () => await focusedFrame(page) === null, 20, () => "Ctrl+Alt+W did not close Ghostty's window");
  // Another Ghostty ends the server.
  await ghostty(page);
  await type(page, "kill $(cat /tmp/.X0-pid)\n");
  await prompt(shellPrompt);
  await run("test \"$(cat /tmp/altgr)\" = ww");
});
