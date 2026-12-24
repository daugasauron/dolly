// shakira's house with its programs in it, on gpu@0 with a real adapter: its past, the way into a room, typing reaches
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
  const found = async (is, near = null, reach = 0) => page.evaluate(`(${(async (picture, near, reach, wide) => {
    const bits = await createImageBitmap(new Blob([Uint8Array.from(atob(picture), c => c.charCodeAt(0))], { type: "image/png" }));
    const canvas = new OffscreenCanvas(bits.width, bits.height), context = canvas.getContext("2d"), scale = bits.width / wide;
    context.drawImage(bits, 0, 0);
    const { data } = context.getImageData(0, 0, bits.width, bits.height);
    let count = 0, sx = 0, sy = 0;
    const columns = new Uint32Array(bits.width), rows = new Uint32Array(bits.height);
    for (let y = 0; y < bits.height; y++) for (let x = 0; x < bits.width; x++) {
      if (near && Math.hypot(x / scale - near[0], y / scale - near[1]) > reach) continue;
      const i = (y * bits.width + x) * 4;
      const r = data[i], g = data[i + 1], b = data[i + 2];
      if (!(COLOUR(r, g, b))) continue;
      count++; sx += x; sy += y; columns[x]++; rows[y]++;
    }
    // Its box leaves out stray pixels: three on the king's white edge made the board begin on him.
    const ends = line => { const most = line.reduce((a, b) => Math.max(a, b), 0) / 10; return [line.findIndex(n => n >= most), line.findLastIndex(n => n >= most)]; };
    const [left, right] = ends(columns), [top, bottom] = ends(rows);
    return count ? { count, x: sx / count / scale, y: sy / count / scale, left: left / scale, top: top / scale, width: (right - left) / scale, height: (bottom - top) / scale } : null;
  }).toString().replace("COLOUR(r, g, b)", is)})(${JSON.stringify([(await page.screenshot()).toString("base64"), near, reach, size.width]).slice(1, -1)})`);
  const light = "r > 215 && g > 205 && b > 180 && b < g - 4", white = "r > 246 && g > 244 && b > 225 && b < r - 4",
    red = "r > 140 && g < 110 && b < 110", blue = "b > 160 && r < 120";
  const until = async (what, met, within) => {
    const end = performance.now() + within;
    while (!await met()) { assert.ok(performance.now() < end, what); await delay(500); }
  };
  try {
    await page.evaluate(() => {
      const watch = setInterval(() => { if (globalThis.__dolly?.gpu?.stats?.presents > 0) { globalThis.firstPicture = performance.now(); clearInterval(watch); } }, 50);
    });
    for (const second of [2, 5, 9, 14]) { await delay(second * 1000 - await page.evaluate(() => performance.now())); await shot(`0-after-${second}-s`); }
    await page.waitForFunction(() => globalThis.__dolly?.gpu?.stats?.presents > 5, null, { timeout: 120_000, polling: 100 });
    console.log(`the first picture ${Math.round(await page.evaluate(() => firstPicture))} ms after the page was opened`);
    // The page of Ladybird's is the only large light thing; the shell comes last and has the keys.
    await until("Ladybird's page is shown", async () => (await found(light))?.count > 20_000, 90_000);
    await delay(20_000);
    await shot("1-house");
    // Two minutes ago and now again: before the first window opened the house is empty of the light page.
    await leader("p"); await delay(1000);
    await shot("1-the-house-a-moment-ago");
    await page.mouse.move(...await at(0.95, 0.5));
    await page.mouse.down();
    await page.mouse.move(...await at(0.02, 0.5), { steps: 20 });
    await page.mouse.up();
    await delay(800);
    await shot("1-the-house-at-its-beginning");
    assert.ok(((await found(light))?.count ?? 0) < 20_000, "at its beginning the page was not there yet");
    await page.mouse.click(...await at(0.5, 0.5)); await delay(800);
    assert.ok((await found(light))?.count > 20_000, "a press is now again");
    // Into the first room.
    await leader("1");
    await delay(700);
    await shot("2-on-the-way-in");
    await delay(5000);
    await shot("3-room");

    // Typed into the shell where it hangs turned: it turns light (the terminal's green is its text's colour).
    await leader("ArrowLeft");
    await delay(1500);
    await type("clear; tail -n 6 /tmp/shakira.log; ls /; cat /etc/dolly/init.slop");
    await delay(5000);
    await page.keyboard.type("echo typed where it hangs", { delay: 25 });
    await delay(3000);
    await shot("4-typed-aslant");
    await page.keyboard.press("Enter");
    await type("printf '\\033[42m\\033[2J\\033[H'");
    await until("what is typed reaches the turned shell", async () => (await found("g > 90", [size.width * 0.53, size.height * 0.62], 40))?.count > 3000, 15_000);
    await type("printf '\\033[0m'; clear");
    await delay(3000);

    // A click on what is seen of the page brings it to the front; then a line is drawn on it as it hangs turned.
    const page_ = await found(light);
    await page.mouse.click(page_.x, page_.top + 8);  // Over the board: a press there draws already.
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
    // The page to the shelf, by its key, and back by a press on what is small of it; then behind the seat, and round to it.
    await leader("a"); await delay(1500);
    const large = await found(light);
    await page.keyboard.press("`"); await delay(700);
    await shot("8-keys");
    await page.keyboard.press("d"); await delay(2500);
    await shot("9-shelf");
    const small = await found(light);
    assert.ok(small && small.count < large.count / 6, "on the shelf the page is small");
    await page.mouse.click(small.x, small.y); await delay(2500);
    assert.ok((await found(light)).count > large.count * 0.8, "a press on it brings it back");
    await leader("Shift+B"); await delay(2500);
    assert.ok(!await found(light) || (await found(light)).count < large.count / 20, "behind the seat it is out of sight");
    await shot("10-put-behind");
    await leader("b"); await delay(250);
    await shot("11-turning");
    await delay(2500);
    await shot("12-turned-round");
    assert.ok((await found(light)).count > large.count * 0.8, "turned round, it hangs there");
    await leader("b"); await delay(2500);
    await leader("q");
    for (const [n, after] of [350, 700, 1500].entries()) { await delay(n ? after - [350, 700][n - 1] : after); await shot(`13-broken-${n + 1}`); }
    // One onto a wall and one onto the floor by their keys; one more thrown to the right by its title.
    await leader("a"); await delay(1500);
    await leader("w"); await delay(2500);
    await shot("14-on-a-wall");
    await leader("h"); await delay(2500);
    await shot("14-back-from-it");
    await leader("w"); await delay(2500);
    await leader("Tab"); await delay(2500);
    await leader("l"); await delay(2500);
    await shot("15-on-the-floor");
    await page.mouse.move(size.width / 2, size.height * 0.31, { steps: 4 });
    await shot("16-left");
    await leader("t"); await delay(6000);
    await leader("h"); await delay(2500);
    await shot("17-the-room");
    await leader("b"); await delay(2500);
    await shot("17-the-fire");
    await leader("b"); await delay(2500);
    // Out through the glass with the front window, in the evening.
    await leader("o"); await delay(3500);
    await leader("x"); await delay(900);
    await shot("17-through-the-glass");
    await delay(3500);
    await shot("17-the-terrace");
    await type("echo written on the terrace"); await delay(1500);
    await shot("17-typed-there");
    // Looked away from and back, another has the keys: taken out and onto a wall, it is what the eye stands before.
    for (const key of ["b", "b", "x", "w"]) { await leader(key); await delay(2500); }
    await shot("17-from-out-there-onto-a-wall");
    await leader("h"); await delay(2500);
    // A picture of the user's own: the browser asks for it, and it hangs framed on a wall.
    const own = await page.screenshot({ type: "jpeg", quality: 85 });
    await leader("i");
    await page.setInputFiles("#file-upload[open] input[type=file]", { name: "evening.jpg", mimeType: "image/jpeg", buffer: own });
    await delay(6000);
    await shot("17-a-picture-of-ones-own");
    // A second one beside it; the eye back at the seat, both hang there still.
    const second = await page.screenshot({ type: "png" });
    await leader("i");
    await page.setInputFiles("#file-upload[open] input[type=file]", { name: "second.png", mimeType: "image/png", buffer: second });
    await delay(6000);
    await shot("17-two-pictures");
    await leader("h"); await delay(2500);
    await shot("17-a-program-before-them");
    await page.keyboard.press("`"); await page.keyboard.press("5"); await delay(2500);
    await leader("h"); await delay(2500);
    await type("clear; grep after /tmp/shakira.log; tail -n 9 /tmp/shakira.log");
    await delay(2500);
    await shot("18-times");
    // A program opened from the next room opens there: the page, by its number, among the agents' dark windows.
    await leader("."); await delay(4000);
    assert.ok(((await found(light))?.count ?? 0) < 20_000, "no page hangs with the agents");
    await leader("e"); await delay(800);
    await shot("19-programs");
    await page.keyboard.press("3");
    await until("the page opens in the room", async () => (await found(light))?.count > 60_000, 30_000);
    await delay(1500);
    await shot("19-opened-there");
    // What it shows is kept from its past: a file, framed on the wall, and the eye goes there.
    const before = (await found(light)).count;
    await leader("p"); await delay(1500);
    await shot("20-its-past");
    await leader("i");
    await until("a kept picture hangs before the eye", async () => Math.abs((await found(light))?.count / before - 1) > 0.05, 15_000);
    await delay(4000);
    await shot("20-kept-on-the-wall");
    console.log("gpu", JSON.stringify(await page.evaluate(() => ({ width: __dolly.gpu.width, height: __dolly.gpu.height, ...__dolly.gpu.stats }))));
  } catch (error) { await shot("failed"); throw error; }
  assert.ok(await page.evaluate(() => __dolly.gpu.stats.presents > 100), "the room is drawn as it moves");
});
