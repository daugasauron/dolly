// From a key to its letter on the page, in Chrome: the Mojo terminal alone (image terminal), on shakira's flat desktop and in its
// room with the other programs, and in the room by itself. The pictures and their times are the browser's own (its
// screencast): a canvas drawn by a Worker cannot be read back in the page. 30 single keys, then 20 at once, 25 ms apart.
// Usage: node demos/shakira/test/keys-browser.mjs [terminal|shakira ...]
import { delay, demoTest } from "../../browser.mjs";

const images = process.argv.length > 2 ? process.argv.slice(2) : ["terminal", "shakira"];
const at = (sorted, part) => Math.round(sorted[Math.min(sorted.length - 1, Math.floor(sorted.length * part))]);

// In a page of its own: where the cursor, the only solid block in the accent colour within BOX (left, top, right and bottom as
// parts of the picture: other windows have such colours too), stands in each picture; -1 where none is seen.
const cursors = async ({ frames, box }) => {
  const found = [];
  let canvas, context, last = 0;
  for (const data of frames) {
    const bits = await createImageBitmap(new Blob([Uint8Array.from(atob(data), c => c.charCodeAt(0))]));
    const w = bits.width, h = bits.height, [left, top, right, bottom] = box.map((part, i) => Math.round(part * (i % 2 ? h : w)));
    canvas ??= new OffscreenCanvas(w, h);
    context ??= canvas.getContext("2d", { willReadFrequently: true });
    context.drawImage(bits, 0, 0);
    const all = context.getImageData(0, 0, w, h).data;
    const accent = (x, y) => { const i = (y * w + x) * 4; return all[i] > 190 && all[i + 1] > 160 && all[i + 2] < 150 && all[i] - all[i + 2] > 80; };
    const solid = (x, y) => { for (let v = 0; v < 9; v++) for (let u = 0; u < 5; u++) if (!accent(x + u, y + v)) return false; return true; };
    const seek = from => { for (let y = from; y < bottom - 9; y++) for (let x = left; x < right - 5; x++) if (accent(x, y) && solid(x, y)) return [x, y]; return null; };
    const place = seek(Math.max(last - 2, top)) ?? seek(top);
    if (place) last = place[1];
    found.push(place ? place[0] : -1);
  }
  return found;
};

for (const image of images) await demoTest(`keys in ${image}`, { image, webgpu: process.env.SOFT ? true : "window", browser: "chromium", timeout: 400_000 }, async ({ open }) => {
  const { page } = await open({ prompt: null,
    setup: page => page.addInitScript(() => { globalThis.keyTimes = []; addEventListener("keydown", () => keyTimes.push(performance.timeOrigin + performance.now()), true); }),
    viewport: process.env.SOFT || process.env.SMALL ? { width: 1280, height: 720 } : { width: 2560, height: 1440 } });
  await page.waitForFunction(() => __dolly?.gpu?.stats?.presents > 0 || __dolly?.transport?.graphicsActive?.(), null, { timeout: 120_000, polling: 100 });
  await delay(image === "shakira" ? 40_000 : 8000);
  const reader = await page.context().browser().newPage(), session = await page.context().newCDPSession(page);
  await page.bringToFront();
  let frames = [];
  session.on("Page.screencastFrame", ({ data, metadata, sessionId }) => {
    frames.push({ data, time: metadata.timestamp * 1000 });
    session.send("Page.screencastFrameAck", { sessionId }).catch(() => {});
  });
  const leader = async key => { await page.keyboard.press("`"); await page.keyboard.press(key); await delay(300); };
  const shown = async box => {
    const places = [];
    for (let n = 0; n < frames.length; n += 20) places.push(...await reader.evaluate(cursors, { box, frames: frames.slice(n, n + 20).map(({ data }) => data) }));
    return places;
  };
  const record = async (box, type) => {
    await page.keyboard.type("clear"); await page.keyboard.press("Enter");
    await delay(2000);
    frames = [];
    await session.send("Page.startScreencast", { format: "jpeg", quality: 90, everyNthFrame: 1 });
    await delay(700);
    await page.evaluate(() => { keyTimes.length = 0; });
    await type();
    const keys = await page.evaluate(() => [...keyTimes]);
    await session.send("Page.stopScreencast");
    return { keys, places: await shown(box) };
  };
  const measure = async (name, box = [0, 0, 1, 1]) => {
    const single = await record(box, async () => { for (let n = 0; n < 30; n++) { await page.keyboard.press("abcdefghij"[n % 10]); await delay(500 + n * 7 % 17); } });
    const took = [];
    single.keys.forEach((key, n) => {
      const before = frames.findLastIndex(({ time }) => time < key), was = single.places[Math.max(before, 0)];
      const after = frames.findIndex(({ time }, i) => time >= key && single.places[i] > was && single.places[i] >= 0);
      if (after >= 0 && (n + 1 >= single.keys.length || frames[after].time < single.keys[n + 1])) took.push(frames[after].time - key);
    });
    took.sort((a, b) => a - b);
    const rate = frames.length / (frames.at(-1).time - frames[0].time) * 1000;
    if (process.env.SHOTS) await page.screenshot({ path: `${process.env.SHOTS}/keys-${name.replaceAll(/[ ,]+/g, "-")}.png` });
    const burst = await record(box, async () => { await page.keyboard.type("abcdefghijabcdefghij", { delay: 25 }); await delay(5000); });
    const end = Math.max(...burst.places), last = frames[burst.places.indexOf(end)].time;
    console.log(`${name}: ${took.length} of 30 keys seen, median ${at(took, 0.5)} ms, nine of ten within ${at(took, 0.9)} ms, worst ${at(took, 1)} ms;`,
      `20 keys pressed in ${Math.round(burst.keys.at(-1) - burst.keys[0])} ms, the last seen ${Math.round(last - burst.keys.at(-1))} ms after it; ${rate.toFixed(0)} pictures a second`);
  };
  if (image !== "shakira") return measure("the terminal alone");
  // The shell comes last and has the keys.
  await measure("the terminal on the flat desktop, five programs", [0.342, 0.55, 0.658, 0.91]);
  const middle = [0.3, 0.29, 0.7, 0.75];
  await leader(" "); await leader("h"); await delay(2500);
  await measure("the terminal in the room, five programs", middle);
  for (let n = 0; n < 4; n++) { await leader("1"); await leader("q"); await delay(6000); }
  await leader("h"); await delay(1500);
  await measure("the terminal in the room by itself", middle);
  await page.keyboard.type("clear; tail -n 12 /tmp/shakira.log"); await page.keyboard.press("Enter"); await delay(2000);
  await page.screenshot({ path: "build/keys-room.png" });
});
