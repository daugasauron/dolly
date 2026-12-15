// A phone's window manager over /dev/win (demos/windows/phone-shell.c) on a phone-sized page with
// touch (Chrome's Pixel 7). The home screen is the launcher (launcher.c), a program of its own, the
// window the shell is told of by its title (-home launcher), whose tile starts its app, shown at the
// screen's size; a tap in it is its press, with the finger's contact; a short swipe up from the
// bottom edge goes home, a long one to the switcher, whose cards show every app live; a card tapped
// is shown, swiped up it closes its app; a swipe in from the left edge is the app's back (the key
// BrowserBack); one along the bottom edge is the app before; the browser's Back and the shell's Back
// on the page's bar are the app's back as well. The page's bar keeps its Keyboard while the shell reads the fingers, so that an
// app can be typed into on a phone. With a real adapter, and on the CPU where the browser gives none. Usage: [DOLLY_BROWSER=firefox] node demos/windows/test/phone-shell-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { phone, phoneContext, workbench } from "../../../test/browser.mjs";

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const fixtures = { "phone-shell.c": "demos/windows/phone-shell.c", "compose.c": "demos/windows/compose.c",
  "compose.h": "demos/windows/compose.h", "text.c": "demos/windows/text.c", "text.h": "demos/windows/text.h",
  "stb_truetype.h": "dist/static/default/stb_truetype.h", "win.h": "demos/windows/win.h", "launcher.c": "demos/windows/launcher.c", "window.c": "demos/windows/test/window.c" };
const red = [0xff, 0x40, 0x40], blue = [0x40, 0x60, 0xff], home = [0x1c, 0x1c, 0x1c];
// Screenshots show gpu@0's canvas in Firefox only without its present without readback (gpu-desktop.mjs).
const launch = { chromium: [], firefox: { "dom.webgpu.allow-present-without-readback": false } };

for (const browser of browsers) for (const adapter of [true, false]) await demoTest(adapter ? "phone shell" : "phone shell on the CPU",
  { image: "system", server: { fixtures }, webgpu: adapter && "window", browser, launch: adapter ? launch[browser] : undefined,
    timeout: 300_000 }, async ({ server, open }) => {
  const { page, submit, text } = await open({ ...await workbench(["gpu", "touch", "clipboard"], ["libdolly-gpu", "libdolly-touch", "libdolly-clipboard"]),
    device: phoneContext(browser), policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
  const get = name => `curl -fsS ${server.origin}/fixture/${name} -o /tmp/ws/${name === "window.c" ? "test/window.c" : name}`;
  assert.equal(await submit(`mkdir -p /tmp/ws/test && ${Object.keys(fixtures).map(get).join(" && ")}`), 0, await text());
  assert.equal(await submit("cc /tmp/ws/phone-shell.c /tmp/ws/compose.c -ldolly-gpu -ldolly-input -ldolly-display -ldolly-touch -ldolly-clipboard " +
    "-o /tmp/ws/phone-shell && cc /tmp/ws/launcher.c /tmp/ws/text.c -o /tmp/ws/launcher && cc /tmp/ws/test/window.c -o /tmp/ws/window"),
    0, await text());
  // The session: the shell and the launcher; when both apps have closed (each log's last line), they
  // are ended.
  const ended = submit("export DOLLY_WINDOWS=/dev/win; /tmp/ws/phone-shell -home launcher & shell=$!; " +
    "/tmp/ws/launcher '/tmp/ws/window one ff4040 64 64 /tmp/ws/one.log' '/tmp/ws/window two 4060ff 64 64 /tmp/ws/two.log' & home=$!; " +
    "until grep -q '^frames' /tmp/ws/one.log 2> /dev/null && grep -q '^frames' /tmp/ws/two.log 2> /dev/null; do sleep 0.2; done; " +
    "kill $home $shell; wait $shell");
  ended.catch(() => {});
  await page.waitForFunction(adapter => adapter ? !document.querySelector("#gpu-display").parentElement.hidden && __dolly.gpu.stats?.frames > 0
    : __dolly.transport.graphicsActive() && Number(document.documentElement.dataset.frameSequence) > 0, adapter, { timeout: 60_000, polling: 100 });
  // The shell's Back on the page's bar, which takes its row below the frame: the frame's size after it.
  await page.locator("#buttons button", { hasText: /^Back$/ }).waitFor();
  await sleep(1000);
  // The frame shown (gpu@0's surface, or the display's frame) and a point of it on the page, in CSS pixels.
  const { width, height } = await page.evaluate(adapter => adapter ? { width: __dolly.gpu.width, height: __dolly.gpu.height }
    : { width: document.querySelector("#display").width, height: document.querySelector("#display").height }, adapter);
  const at = (x, y) => page.evaluate(([x, y, adapter]) => {
    const canvas = document.querySelector(adapter ? "#gpu-display" : "#display");
    const bounds = (adapter ? canvas.parentElement : canvas).getBoundingClientRect();
    const { width, height } = adapter ? __dolly.gpu : canvas, scale = Math.min(bounds.width / width, bounds.height / height);
    return [bounds.left + (bounds.width - width * scale) / 2 + x * scale, bounds.top + (bounds.height - height * scale) / 2 + y * scale];
  }, [x, y, adapter]);
  const { fingers, tap, press } = await phone(browser, page);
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
  // A finger has been seen: on a phone (Chrome's Pixel 7; Firefox here is a desktop's, with a mouse
  // that hovers) the page shows its Keyboard beside the shell's Back.
  if (browser === "chromium") {
    await press("Keyboard");
    assert.equal(await page.evaluate(() => document.activeElement?.id), "keyboard", "the bar's Keyboard gives the phone's keyboard the focus");
  }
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
  // The browser's Back, once a finger has pressed: the app's back too, and the page stays.
  const address = page.url();
  await page.evaluate(() => history.back());
  await sleep(1000);
  assert.equal(page.url(), address);
  await press("Back");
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
  // What the apps' logs hold, a short line each: the phone's terminal is too narrow for the logs.
  const facts = { size: `-cx 'size ${width} ${height}' one`, press: "-c '^press [0-9-]* [0-9-]* [1-9]' one",
    back: "-cx 'key BrowserBack' one", hidden: "-cx 'shown 0' one", twoBack: "-cx 'key BrowserBack' two", twoPress: "-c '^press ' two",
    twoHidden: "-cx 'shown 0' two" };
  await submit(Object.entries(facts).map(([name, grep]) => `printf 'F ${name} '; grep ${grep.replace(/ (one|two)$/, " /tmp/ws/$1.log")}`).join("; ") +
    "; for log in one two; do printf 'F frames-%s ' $log; sed -n 's/^frames //p' /tmp/ws/$log.log; done");
  const fact = Object.fromEntries([...(await text()).matchAll(/^F ([a-zA-Z-]+) (\d+)$/gm)].map(([, name, value]) => [name, Number(value)]));
  const logs = JSON.stringify(fact);
  assert.ok(fact.size >= 1 && fact.press >= 1, logs);
  assert.equal(fact.back, 3, logs);
  assert.ok(fact.twoBack === 0 && fact.twoPress === 0, logs);
  // Hidden apps were told so; in the switcher both were shown, and drew.
  assert.ok(fact.hidden >= 1 && fact.twoHidden >= 1, logs);
  assert.ok(fact["frames-one"] > 10 && fact["frames-two"] > 10, logs);
});
