// shakira's room with its programs in it, on gpu@0 with a real adapter: a drag tips the desktop into it, typing reaches
// the shell and a line is drawn on a page where the pointer is while both hang turned; glass, cards and a window that
// breaks. Pictures and shakira's own times go to SHOTS.
// Usage: [DOLLY_BROWSER=firefox] [SHOTS=DIRECTORY] [PHONE=1] node demos/shakira/test/shakira-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest } from "../../browser.mjs";

const shots = process.env.SHOTS, phone = process.env.PHONE;
const launch = { chromium: [], firefox: { "dom.webgpu.allow-present-without-readback": false } };
// SOFT: drawn by the processor, to see that it runs and not how fast.
const soft = process.env.SOFT;
const size = soft && !phone ? { width: 1120, height: 630 } : phone ? { width: 412, height: 915 } : { width: 2560, height: 1440 };

for (const browser of browsers) await demoTest(`shakira${phone ? " on a phone's screen" : ""}`, { image: "shakira", webgpu: soft ? true : "window", browser,
  launch: launch[browser], timeout: 400_000 }, async ({ open }) => {
  const { page } = await open({ prompt: null, ...phone ? { device: { viewport: size, deviceScaleFactor: 2.625, hasTouch: true, isMobile: browser === "chromium" } }
    : { viewport: size } });
  page.on("console", message => console.log(`page: ${message.text()}`));
  const shot = async name => { if (shots) await page.screenshot({ path: `${shots}/shakira-${browser}${phone ? "-phone" : ""}${soft ? "-soft" : ""}-${name}.png` }); };
  const leader = async key => { await page.keyboard.press("`"); await page.keyboard.press(key); };
  const type = async text => { await page.keyboard.type(text, { delay: 25 }); await page.keyboard.press("Enter"); };
  const at = (x, y) => page.evaluate(([x, y]) => {
    const box = document.querySelector("#gpu-display").getBoundingClientRect();
    return [box.left + x * box.width, box.top + y * box.height];
  }, [x, y]);
  // What of the screen is in a colour: how much of it, its box and its middle, all of the screen or within REACH of a point.
  const looks = await page.context().newPage();
  const found = async (is, near = null, reach = 0) => looks.evaluate(async ([picture, is, near, reach, wide]) => {
    const bits = await createImageBitmap(new Blob([Uint8Array.from(atob(picture), c => c.charCodeAt(0))], { type: "image/png" }));
    const canvas = new OffscreenCanvas(bits.width, bits.height), context = canvas.getContext("2d"), scale = bits.width / wide;
    context.drawImage(bits, 0, 0);
    const { data } = context.getImageData(0, 0, bits.width, bits.height), test = new Function("r", "g", "b", `return ${is}`);
    let count = 0, sx = 0, sy = 0, left = 1e9, top = 1e9, right = -1, bottom = -1;
    for (let y = 0; y < bits.height; y++) for (let x = 0; x < bits.width; x++) {
      if (near && Math.hypot(x / scale - near[0], y / scale - near[1]) > reach) continue;
      const i = (y * bits.width + x) * 4;
      if (!test(data[i], data[i + 1], data[i + 2])) continue;
      count++; sx += x; sy += y; left = Math.min(left, x); right = Math.max(right, x); top = Math.min(top, y); bottom = Math.max(bottom, y);
    }
    return count ? { count, x: sx / count / scale, y: sy / count / scale, left: left / scale, top: top / scale, width: (right - left) / scale, height: (bottom - top) / scale } : null;
  }, [(await page.screenshot()).toString("base64"), is, near, reach, size.width]);
  const light = "r > 215 && g > 205 && b > 180 && b < g - 4", white = "r > 240 && g > 238 && b > 228", green = "g > 90 && g > r * 1.6 && g > b * 1.6",
    red = "r > 140 && g < 110 && b < 110", blue = "b > 160 && r < 120";
  const until = async (what, met, within) => {
    const end = performance.now() + within;
    while (!await met()) { assert.ok(performance.now() < end, what); await delay(500); }
  };
  try {
    await page.waitForFunction(() => globalThis.__dolly?.gpu?.stats?.presents > 5, null, { timeout: 120_000, polling: 100 });
    console.log(`drawn after ${Math.round(performance.now())} ms`);
    // The page of Ladybird's is the only large light thing; the shell comes last and has the keys.
    await until("Ladybird's page is shown", async () => (await found(light))?.count > 20_000, 90_000);
    await delay(20_000);
    await shot("1-flat");
    await page.mouse.move(...await at(0.5, 0.996));
    await page.mouse.down();
    await page.mouse.move(...await at(0.47, 0.996), { steps: 12 });
    await delay(250);
    await shot("2-tipping");
    await page.mouse.up();
    await delay(6000);
    await shot("3-room");

    // Typed into the shell where it hangs turned: it turns green.
    await leader("4");
    await leader("ArrowLeft");
    await delay(1500);
    await type("clear; tail -n 6 /tmp/shakira.log; ls /");
    await delay(2000);
    await shot("4-typed-aslant");
    await type("printf '\\033[42m\\033[2J\\033[H'");
    await until("what is typed reaches the turned shell", async () => (await found(green))?.count > 20_000, 15_000);
    await type("printf '\\033[0m'; clear");
    await delay(1000);

    // A click on what is seen of the page brings it to the front; then a line is drawn on it as it hangs turned.
    const page_ = await found(light);
    await page.mouse.click(page_.x, page_.y);
    await delay(2500);
    const board = await found(white);
    const from = [board.left + board.width * 0.25, board.top + board.height * 0.45], to = [board.left + board.width * 0.7, board.top + board.height * 0.6];
    assert.ok(board.count > 5000 && !await found(red, from, 30), "a clean board is seen");
    await page.mouse.move(...from);
    await page.mouse.down();
    await delay(300);
    await page.mouse.move(...to, { steps: 20 });
    await page.mouse.up();
    await delay(1500);
    await shot("5-drawn-aslant");
    const dot = await found(red, from, 30), end = await found(blue, to, 12);
    assert.ok(dot && end, "the line begins and ends where the pointer did");
    const off = Math.hypot(dot.x - from[0], dot.y - from[1]);
    console.log(`pressed at ${from.map(Math.round)}, the dot's middle is ${off.toFixed(1)} px from there; the board is ${board.width} x ${board.height} px on the screen`);
    assert.ok(off < 6, `the dot is ${off} px from where the pointer was`);

    await leader("h");
    await delay(1500);
    await shot("6-sharp");
    await leader("g");
    await delay(1200);
    await shot("7-glass");
    await leader("g"); await leader("s");
    await delay(1500);
    await shot("8-cards");
    await leader("f"); await leader("f");
    await delay(2500);
    await leader("q");
    for (const [n, after] of [350, 700, 1500].entries()) { await delay(n ? after - [350, 700][n - 1] : after); await shot(`9-broken-${n + 1}`); }
    await leader("4"); await leader("h");
    await delay(5000);
    await type("clear; cat /tmp/shakira.log");
    await delay(2500);
    await shot("10-times");
    console.log("gpu", JSON.stringify(await page.evaluate(() => ({ width: __dolly.gpu.width, height: __dolly.gpu.height, ...__dolly.gpu.stats }))));
  } catch (error) { await shot("failed"); throw error; }
  assert.ok(await page.evaluate(() => __dolly.gpu.stats.presents > 100), "the room is drawn as it moves");
});
