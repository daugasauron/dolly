// What the window system's tests share: a session with the managers of the cher-build package
// (cher, phone-shell, solo, nest, bar, launcher, drain-input) and tina, which test/window.c links; and
// the frame the page shows, its pixels read and pressed.
import assert from "node:assert/strict";
import { delay, framePoint } from "../../browser.mjs";
import { workbench } from "../../../test/browser.mjs";

// open()'s options, with packages and host modules more and the server's fixtures reachable.
export const windowSession = async (server, packages = [], hosts = []) => ({
  ...await workbench(["aretha", "gpu", "touch", "clipboard", ...hosts], ["cher-build", "tina", ...packages]),
  policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
// test/window.c, for a server's fixtures, and the command that builds it as /tmp/ws/window.
export const windowFixture = { "window.c": "demos/cher/test/window.c" };
export const buildWindow = server => `mkdir -p /tmp/ws && curl -fsS ${server.origin}/fixture/window.c -o /tmp/ws/window.c && ` +
  "cc /tmp/ws/window.c -ltina -o /tmp/ws/window";

// In a session's script: until so many windows are open (their numbers go on from one manager to the next).
export const opened = count => `until test $(ls -d /dev/win/[0-9]* 2> /dev/null | wc -l) = ${count}; do sleep 0.1; done`;

// The frames the display has shown, counted.
export const frames = page => page.evaluate(() => Number(document.documentElement.dataset.frameSequence ?? 0));
// A manager's first frames: more of them than the count the display had before it.
export const drawing = (page, before) => page.waitForFunction(before => __dolly.transport.graphicsActive() &&
  Number(document.documentElement.dataset.frameSequence) > before + 2, before, { timeout: 60_000, polling: 50 });

// The number of the pixels of the display's last frame within 8 of each colour, in all of it or in a
// box { x, y, width, height }.
export const pixels = (page, colours, box) => page.evaluate(async ([colours, box]) => {
  const image = await __dolly.frame(), counts = colours.map(() => 0);
  if (!image) return counts;
  const { x, y, width, height } = box ?? { x: 0, y: 0, width: image.width, height: image.height };
  for (let row = y; row < Math.min(y + height, image.height); row++) {
    for (let column = x; column < Math.min(x + width, image.width); column++) {
      const at = (row * image.width + column) * 4;
      colours.forEach((colour, index) => {
        if (colour.every((value, channel) => Math.abs(image.data[at + channel] - value) <= 8)) counts[index]++;
      });
    }
  }
  return counts;
}, [colours, box]);

export async function until(what, check, timeout = 30_000) {
  for (const deadline = Date.now() + timeout; ;) {
    const value = await check();
    if (value) return value;
    if (Date.now() > deadline) throw new Error(`never: ${what}`);
    await delay(50);
  }
}
// Waits for a colour at a point of the frame.
export async function shows(page, x, y, colour, what) {
  const at = { x: Math.floor(x), y: Math.floor(y), width: 1, height: 1 };
  await until(`${what}: ${colour} at ${at.x}, ${at.y}`, async () => (await pixels(page, [colour], at))[0] === 1);
}
export const click = async (page, x, y) => page.mouse.click(...await framePoint(page, x, y));

// A finger drawn from one point of the frame to another; `fingers` is phone()'s (test/browser.mjs).
export async function swipe(page, fingers, from, to) {
  const [start, end] = [await framePoint(page, ...from), await framePoint(page, ...to)];
  await fingers("touchStart", [start]);
  for (let step = 1; step <= 8; step++) {
    await fingers("touchMove", [[start[0] + (end[0] - start[0]) * step / 8, start[1] + (end[1] - start[1]) * step / 8]]);
    await delay(16);
  }
  await fingers("touchEnd", [end]);
}

// The numbers a session's greps count, by name: each command's output a short line, which a phone's
// narrow terminal does not cut.
export async function facts({ submit, text }, commands) {
  assert.equal(await submit(`clear; ${Object.entries(commands).map(([name, command]) => `printf 'F ${name} %s\\n' "$(${command})"`).join("; ")}`), 0);
  return Object.fromEntries([...(await text()).matchAll(/^F (\S+) (.*)$/gm)].map(([, name, value]) => [name, value.trim()]));
}
