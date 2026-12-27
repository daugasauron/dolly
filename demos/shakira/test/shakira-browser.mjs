// shakira's house with its programs in it, on gpu@0 with a real adapter: the photograph hangs in the
// first room, the finder opens a shell, typing reaches it, its title carries it, and the house in one's hands leads into
// another room. Pictures go to SHOTS.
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
  const faults = [];
  page.on("console", message => { console.log(`page: ${message.text()}`); if (/out of bounds|RuntimeError/.test(message.text())) faults.push(message.text()); });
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
  const cream = "r > 200 && g > 180 && b > 130 && b < g - 12 && r - g < 45", sea = "r < 90 && b > 80 && b > r + 40 && b > g + 8";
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
    await delay(20_000);
    await shot("1-house");
    // The photograph that the first cable begins at hangs in the first room: its cream sky and its blue sea, by their pixels.
    await leader("1"); await delay(5000);
    await shot("2-room");
    const enough = size.width * size.height * 0.015;
    await until("the photograph is seen", async () => (await found(cream))?.count > enough && (await found(sea))?.count > enough, 60_000);

    // A new terminal by three letters and Enter: it opens before the eye, and what is typed is its own.
    await leader(" "); await delay(800);
    await page.keyboard.type("term", { delay: 40 }); await delay(500);
    await shot("5-programs");
    await page.keyboard.press("Enter"); await delay(6000);
    // Ctrl+C ends what runs in the terminal, not the house: the green below is that terminal's.
    await type("sleep 600"); await delay(500);
    await page.keyboard.press("Control+c"); await delay(500);
    // A green by its number: of the sixteen names the terminal shows only yellow and grey in colour.
    await type("printf '\\033[48;5;34m\\033[2J\\033[H'");
    const green = "g > 90 && r < 90 && b < 120";
    await until("what is typed reaches the new shell", async () => (await found(green))?.count > 30_000, 15_000);
    await shot("6-typed");

    // Carried by its title, it hangs where it is let go.
    const before = await found(green);
    const title = [before.left + before.width * 0.3, before.top - size.height * 0.02];
    await page.mouse.move(...title);
    await page.mouse.down();
    await page.mouse.move(title[0] + size.width * 0.08, title[1] + size.height * 0.1, { steps: 15 });
    await page.mouse.up();
    await delay(1500);
    await shot("7-carried");
    const after = await found(green);
    assert.ok(after.x - before.x > size.width * 0.05 && after.y - before.y > size.height * 0.06, "it went with the hand");

    // The house in one's hands: a press on another room is the way into it, and the green shell is not there.
    // It comes up in half a second, or in nine pictures where those take longer; a press before that is not on the room it will be on.
    const pictures = () => page.evaluate(() => __dolly.gpu.stats.presents), floor = await pictures();
    await leader("v"); await delay(1500);
    await until("the house comes up", async () => await pictures() >= floor + 14, 30_000);
    await shot("8-the-house");
    assert.ok((await found(green)).count > 100, "in the model its window shows the same");
    await page.mouse.click(...await at(0.78, 0.42)); await delay(500); // The bare wall of the sixth room.
    await shot("9-into-it");
    await until("in the other room it is not", async () => ((await found(green))?.count ?? 0) < 20_000, 30_000);
    await shot("10-another-room");

    // Windows open while the pointer goes about: one asked for where it is before it was ever drawn ended the house (26 December).
    for (let window = 0; window < 6; window++) {
      await leader(window ? "a" : "t");  // A terminal, and others like it: one asked for again is the same one.
      for (let step = 0; step < 40; step++) { await page.mouse.move(size.width * (0.2 + 0.6 * (step % 20) / 20), size.height * (0.3 + 0.01 * step)); await delay(50); }
    }
    assert.deepEqual(faults, [], "no program ended by a fault");
    await shot("11-six-more");
    console.log("gpu", JSON.stringify(await page.evaluate(() => ({ width: __dolly.gpu.width, height: __dolly.gpu.height, ...__dolly.gpu.stats }))));
  } catch (error) { await shot("failed"); throw error; }
  assert.ok(await page.evaluate(() => __dolly.gpu.stats.presents > 100), "the room is drawn as it moves");
});
