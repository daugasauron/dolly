// Windows as files (kernel/windows.c) under wm (demos/windows/wm.c), on gpu@0 with a real adapter,
// and on the CPU into the display's frames where the browser gives no adapter: two windows of test/window.c drawn, framed and composed; a click focuses and raises a window and
// its keys go there from the first, a press in the window's own pixels; a title bar drags its
// window; a window minimized by its box comes back by its button on the taskbar (taskbar.c, a
// program of its own, a dock window); the close boxes end both programs. A session's script
// starts wm and the programs, and ends wm. A window's frames are paced by the manager's
// (WIN_EVENT_FRAME). Usage: [DOLLY_BROWSER=firefox] node demos/windows/test/windows-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { workbench } from "../../../test/browser.mjs";

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const fixtures = { "wm.c": "demos/windows/wm.c", "compose.c": "demos/windows/compose.c", "compose.h": "demos/windows/compose.h",
  "text.c": "demos/windows/text.c", "text.h": "demos/windows/text.h", "stb_truetype.h": "dist/static/default/stb_truetype.h",
  "win.h": "demos/windows/win.h", "taskbar.c": "demos/windows/taskbar.c", "window.c": "demos/windows/test/window.c" };
// wm's frame (wm.c): a title bar of 22 pixels over a window, a border of 2, the close box 14
// pixels square 4 from the bar's right end. Windows open cascaded from (40, 62), 30 apart.
const one = { x: 40, y: 62 }, two = { x: 70, y: 92 }, size = { width: 480, height: 320 };
const closeBox = ({ x, y }) => [x + size.width - 4 - 7, y - 22 + 4 + 7];
const minimizeBox = ({ x, y }) => [x + size.width - 4 - 14 - 6 - 7, y - 22 + 4 + 7];
// The taskbar's buttons (taskbar.c): 160 pixels wide, 4 apart, along a bar of 28 at the bottom.
const button = (index, height) => [4 + index * 164 + 80, height - 14];
// Screenshots show gpu@0's canvas in Firefox only without its present without readback (gpu-desktop.mjs).
const launch = { chromium: [], firefox: { "dom.webgpu.allow-present-without-readback": false } };

for (const browser of browsers) for (const adapter of [true, false]) await demoTest(adapter ? "windows" : "windows on the CPU",
  { image: "system", server: { fixtures }, webgpu: adapter && "window", browser, launch: adapter ? launch[browser] : undefined,
    timeout: 300_000 }, async ({ server, open }) => {
  const { page, submit, text } = await open({ ...await workbench(["gpu"], ["libdolly-gpu"]),
    policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
  const get = (name, path) => `curl -fsS ${server.origin}/fixture/${name} -o ${path}`;
  assert.equal(await submit(`mkdir -p /tmp/ws/test && ${["wm.c", "compose.c", "compose.h", "text.c", "text.h", "stb_truetype.h", "win.h", "taskbar.c"].map(name => get(name, `/tmp/ws/${name}`)).join(" && ")} && ` +
    `${get("window.c", "/tmp/ws/test/window.c")}`), 0, await text());
  assert.equal(await submit("cc /tmp/ws/wm.c /tmp/ws/compose.c /tmp/ws/text.c -ldolly-gpu -ldolly-input -ldolly-display -o /tmp/ws/wm && " +
    "cc /tmp/ws/taskbar.c /tmp/ws/text.c -o /tmp/ws/taskbar && cc /tmp/ws/test/window.c -o /tmp/ws/window"), 0, await text());
  // The session: wm, the second window once the first is there (so that each has its place), the
  // taskbar; when both windows have closed, the taskbar and wm are ended.
  const ended = submit("export DOLLY_WINDOWS=/dev/win; /tmp/ws/wm & wm=$!; " +
    "/tmp/ws/window one ff4040 480 320 /tmp/ws/one.log & one=$!; until test -e /dev/win/1; do sleep 0.1; done; " +
    "/tmp/ws/window two 4060ff 480 320 /tmp/ws/two.log & two=$!; until test -e /dev/win/2; do sleep 0.1; done; " +
    "/tmp/ws/taskbar & bar=$!; wait $one; wait $two; kill $bar $wm; wait $wm");
  ended.catch(() => {});
  await page.waitForFunction(adapter => adapter ? !document.querySelector("#gpu-display").parentElement.hidden && __dolly.gpu.stats?.frames > 30
    : __dolly.transport.graphicsActive() && Number(document.documentElement.dataset.frameSequence) > 30, adapter, { timeout: 60_000, polling: 100 });
  // A point of the frame (gpu@0's surface, or the display's frame, the same size) on the page.
  const at = (x, y) => page.evaluate(([x, y, adapter]) => {
    const canvas = document.querySelector(adapter ? "#gpu-display" : "#display");
    const bounds = (adapter ? canvas.parentElement : canvas).getBoundingClientRect();
    const { width, height } = adapter ? __dolly.gpu : canvas, scale = Math.min(bounds.width / width, bounds.height / height);
    return [bounds.left + (bounds.width - width * scale) / 2 + x * scale, bounds.top + (bounds.height - height * scale) / 2 + y * scale];
  }, [x, y, adapter]);
  const colour = async (x, y) => {
    const [left, top] = await at(x, y);
    const png = (await page.screenshot({ clip: { x: left, y: top, width: 1, height: 1 } })).toString("base64");
    return page.evaluate(async png => {
      const image = new Image();
      image.src = `data:image/png;base64,${png}`;
      await image.decode();
      const context = Object.assign(document.createElement("canvas"), { width: 1, height: 1 }).getContext("2d");
      context.drawImage(image, 0, 0);
      return [...context.getImageData(0, 0, 1, 1).data.subarray(0, 3)];
    }, png);
  };
  const close = (a, b) => a.every((value, index) => Math.abs(value - b[index]) <= 24);
  const red = [0xff, 0x40, 0x40], blue = [0x40, 0x60, 0xff], accent = [0xf2, 0xd4, 0x5c];
  const shows = async (x, y, expected, what) => {
    for (let tried = 0; !close(await colour(x, y), expected); tried++) {
      assert.ok(tried < 50, `${what}: (${x}, ${y}) shows ${await colour(x, y)}`);
      await sleep(100);
    }
  };
  // Two windows, the second over the first and focused: its title bar in the accent.
  await shows(one.x + 10, one.y + 100, red, "window one");
  await shows(two.x + size.width - 10, two.y + size.height - 10, blue, "window two");
  await shows(two.x + 100, two.y - 12, accent, "window two's title bar");
  // A click into the first focuses and raises it; the keys at once after it go there.
  await page.mouse.click(...await at(one.x + 10, one.y + 100));
  await page.keyboard.type("abc");
  await shows(two.x + 100, two.y + 100, red, "window one raised");
  await page.mouse.click(...await at(two.x + size.width - 10, two.y + 200));
  await page.keyboard.type("xyz");
  await shows(two.x + 100, two.y + 100, blue, "window two raised");
  // The first window's title bar dragged by (300, 100).
  await page.mouse.move(...await at(one.x + 200, one.y - 12));
  await page.mouse.down();
  for (let step = 1; step <= 10; step++) await page.mouse.move(...await at(one.x + 200 + step * 30, one.y - 12 + step * 10));
  await page.mouse.up();
  const moved = { x: one.x + 300, y: one.y + 100 };
  await shows(moved.x + size.width - 10, moved.y + size.height - 10, red, "window one dragged");
  // The second minimized by its box, then back by its button on the taskbar, the second there.
  const desktop = [0x1c, 0x1c, 0x1c], screenHeight = await page.evaluate(adapter => adapter ? __dolly.gpu.height
    : document.querySelector("#display").height, adapter);
  await page.mouse.click(...await at(...minimizeBox(two)));
  await shows(two.x + 10, two.y + 10, desktop, "window two minimized");
  await page.mouse.click(...await at(...button(1, screenHeight)));
  await shows(two.x + 10, two.y + 10, blue, "window two raised by the taskbar");
  await sleep(1000);
  // Closed by their close boxes, the top one first: the programs end, then wm.
  await page.mouse.click(...await at(...closeBox(moved)));
  await page.mouse.click(...await at(...closeBox(two)));
  assert.equal(await ended, 0, await text());
  console.log(`windows ${browser}${adapter ? "" : " on the CPU"}: ${(await text()).match(/wm: \d+ frames[^\n]*/)?.[0]}`);
  // What the windows' logs hold, a short line each, which the terminal's rows do not cut: the
  // keys in order, the presses, the frames shown and how soon.
  const facts = {
    keys1: "sed -n 's/^key //p' /tmp/ws/one.log | tr -d '\\n'", keys2: "sed -n 's/^key //p' /tmp/ws/two.log | tr -d '\\n'",
    press1: "grep -cx 'press 10 100' /tmp/ws/one.log", press2: `grep -cx 'press ${size.width - 10} 200' /tmp/ws/two.log`,
    frames1: "sed -n 's/^frames //p' /tmp/ws/one.log", frames2: "sed -n 's/^frames //p' /tmp/ws/two.log",
    shown1: "sed -n 's/^shown after //p' /tmp/ws/one.log", shown2: "sed -n 's/^shown after //p' /tmp/ws/two.log" };
  assert.equal(await submit(Object.entries(facts).map(([name, command]) => `printf 'F ${name} %s\\n' "$(${command})"`).join("; ")), 0);
  const fact = Object.fromEntries([...(await text()).matchAll(/^F (\w+) (.*)$/gm)].map(([, name, value]) => [name, value]));
  const logs = JSON.stringify(fact);
  assert.equal(fact.keys1, "abc", logs);
  assert.equal(fact.keys2, "xyz", logs);
  assert.ok(Number(fact.press1) >= 1 && Number(fact.press2) >= 1, logs);
  console.log(`windows ${browser}${adapter ? "" : " on the CPU"}: frames shown, one ${fact.frames1} (${fact.shown1}), two ${fact.frames2} (${fact.shown2})`);
  assert.ok(Number(fact.frames1) > 30 && Number(fact.frames2) > 30, logs);
});
