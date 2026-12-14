// A phone's window manager over /dev/win (demos/windows/phone-shell.c) on a phone-sized page with
// touch (Chrome's Pixel 7): a tile of the home screen starts its app, shown at the screen's size
// with the gesture bar's inset; a tap in it is its press; a short swipe up from the bottom edge goes
// home, a long one to the switcher, whose cards show every app live; a card tapped is shown, swiped
// up it closes its app; a swipe in from the left edge is the app's back; one along the bottom edge
// is the app before. With a real adapter, and on the CPU where the browser gives none. Usage: [DOLLY_BROWSER=firefox] node demos/windows/test/phone-shell-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { phone, phoneContext, workbench } from "../../../test/browser.mjs";

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const fixtures = { "phone-shell.c": "demos/windows/phone-shell.c", "compose.c": "demos/windows/compose.c",
  "compose.h": "demos/windows/compose.h", "text.c": "demos/windows/text.c", "text.h": "demos/windows/text.h",
  "stb_truetype.h": "dist/static/default/stb_truetype.h", "win.h": "demos/windows/win.h", "window.c": "demos/windows/test/window.c" };
const red = [0xff, 0x40, 0x40], blue = [0x40, 0x60, 0xff], home = [0x1c, 0x1c, 0x1c];
// Screenshots show gpu@0's canvas in Firefox only without its present without readback (gpu-desktop.mjs).
const launch = { chromium: [], firefox: { "dom.webgpu.allow-present-without-readback": false } };

for (const browser of browsers) for (const adapter of [true, false]) await demoTest(adapter ? "phone shell" : "phone shell on the CPU",
  { image: "system", server: { fixtures }, webgpu: adapter && "window", browser, launch: adapter ? launch[browser] : undefined,
    timeout: 300_000 }, async ({ server, open }) => {
  const { page, submit, text } = await open({ ...await workbench(["gpu", "touch"], ["libdolly-gpu", "libdolly-touch"]),
    device: phoneContext(browser), policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
  const get = name => `curl -fsS ${server.origin}/fixture/${name} -o /tmp/ws/${name === "window.c" ? "test/window.c" : name}`;
  assert.equal(await submit(`mkdir -p /tmp/ws/test && ${Object.keys(fixtures).map(get).join(" && ")}`), 0, await text());
  assert.equal(await submit("cc /tmp/ws/phone-shell.c /tmp/ws/compose.c /tmp/ws/text.c -ldolly-gpu -ldolly-input -ldolly-display -ldolly-touch " +
    "-o /tmp/ws/phone-shell && cc /tmp/ws/test/window.c -o /tmp/ws/window"), 0, await text());
  const ended = submit("/tmp/ws/phone-shell '/tmp/ws/window one ff4040 64 64 /tmp/ws/one.log' '/tmp/ws/window two 4060ff 64 64 /tmp/ws/two.log'");
  ended.catch(() => {});
  await page.waitForFunction(adapter => adapter ? !document.querySelector("#gpu-display").parentElement.hidden && __dolly.gpu.stats?.frames > 0
    : __dolly.transport.graphicsActive() && Number(document.documentElement.dataset.frameSequence) > 0, adapter, { timeout: 60_000, polling: 100 });
  // The frame shown (gpu@0's surface, or the display's frame) and a point of it on the page, in CSS pixels.
  const { width, height } = await page.evaluate(adapter => adapter ? { width: __dolly.gpu.width, height: __dolly.gpu.height }
    : { width: document.querySelector("#display").width, height: document.querySelector("#display").height }, adapter);
  const at = (x, y) => page.evaluate(([x, y, adapter]) => {
    const canvas = document.querySelector(adapter ? "#gpu-display" : "#display");
    const bounds = (adapter ? canvas.parentElement : canvas).getBoundingClientRect();
    const { width, height } = adapter ? __dolly.gpu : canvas, scale = Math.min(bounds.width / width, bounds.height / height);
    return [bounds.left + (bounds.width - width * scale) / 2 + x * scale, bounds.top + (bounds.height - height * scale) / 2 + y * scale];
  }, [x, y, adapter]);
  const { fingers, tap } = await phone(browser, page);
  const swipe = async (from, to) => {
    const [start, end] = [await at(...from), await at(...to)];
    await fingers("touchStart", [start]);
    for (let step = 1; step <= 8; step++) {
      await fingers("touchMove", [[start[0] + (end[0] - start[0]) * step / 8, start[1] + (end[1] - start[1]) * step / 8]]);
      await sleep(16);
    }
    await fingers("touchEnd", [end]);
  };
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
  const shows = async (x, y, expected, what) => {
    for (let tried = 0; ; tried++) {
      const seen = await colour(x, y);
      if (seen.every((value, index) => Math.abs(value - expected[index]) <= 24)) return;
      assert.ok(tried < 50, `${what}: (${x}, ${y}) shows ${seen}`);
      await sleep(100);
    }
  };
  // phone-shell.c's layout: tiles three to a row, 24 apart from 96 down; cards two to a row from 48.
  const tile = index => { const size = Math.floor((width - 24 * 4) / 3); return [24 + index % 3 * (size + 24) + size / 2, 96 + size / 2]; };
  const cardWidth = Math.floor((width - 24 * 3) / 2), cardHeight = Math.floor(cardWidth * height / width);
  const card = index => [24 + index % 2 * (cardWidth + 24) + cardWidth / 2, 48 + cardHeight / 2];
  const middle = [width / 2, height / 2], bottom = y => [width / 2, height - y];

  await tap(await at(...tile(0)));
  await shows(...middle, red, "app one, from its tile");
  await tap(await at(...middle));
  await swipe(bottom(16), bottom(200));
  await shows(...middle, home, "the home screen, after a short swipe up");
  await tap(await at(...tile(1)));
  await shows(...middle, blue, "app two, from its tile");
  await swipe(bottom(16), [width / 2, height * 0.4]);
  // The switcher: two, the app used last, then one.
  await shows(...card(0), blue, "app two's card");
  await shows(...card(1), red, "app one's card");
  await sleep(1000);
  await tap(await at(...card(1)));
  await shows(...middle, red, "app one, from its card");
  await swipe([4, height / 2], [300, height / 2]);
  await swipe([width / 2 - 200, height - 16], [width / 2 + 200, height - 16]);
  await shows(...middle, blue, "app two, the app before, along the bottom edge");
  await swipe(bottom(16), [width / 2, height * 0.4]);
  await shows(...card(0), blue, "the switcher again");
  // Each card swiped up closes its app: then the shell ends.
  for (const _ of [0, 1]) {
    await swipe(card(0), [card(0)[0], 60]);
    await sleep(1000);
  }
  assert.equal(await ended, 0, await text());
  console.log(`phone shell: ${(await text()).match(/phone-shell: \d+ frames[^\n]*/)?.[0]}`);
  assert.equal(await submit("printf '%s%s\\n' LOG ONE; cat /tmp/ws/one.log; printf '%s%s\\n' LOG TWO; cat /tmp/ws/two.log"), 0);
  const [first, second] = (await text()).split("LOGONE\n").at(-1).split("LOGTWO\n").map(log => log.trim().split("\n"));
  assert.ok(first.includes(`size ${width} ${height}`) && first.includes("insets 0 0 0 48"), first.join("\n"));
  assert.ok(first.some(line => line.startsWith("press ")) && first.includes("back"), first.join("\n"));
  assert.ok(!second.includes("back") && !second.some(line => line.startsWith("press ")), second.join("\n"));
  // Hidden apps were told so; in the switcher both were shown, and drew.
  assert.ok(first.includes("shown 0") && second.includes("shown 0"), `${first.join("\n")}\n${second.join("\n")}`);
  const frames = log => Number(log.find(line => line.startsWith("frames "))?.slice(7));
  assert.ok(frames(first) > 10 && frames(second) > 10, `${first.join("\n")}\n${second.join("\n")}`);
});
