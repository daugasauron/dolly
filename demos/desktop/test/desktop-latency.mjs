// How fast the desktop image answers, printed and not judged: from an input
// sent to the page to the display's next frame, and to its last frame before
// a quiet quarter second (or five seconds of frames), for a key in Ghostty and in Mousepad, a menu, a
// click and each program's start; and the frames a second of a window's drag.
// Usage: [DOLLY_BROWSER=firefox] [DOLLY_WINDOW=1] node demos/desktop/test/desktop-latency.mjs
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, framePoint } from "../../browser.mjs";

const at = (page, x, y) => framePoint(page, x + 0.5, y + 0.5);
// Starts the page's clock; the display's frames stop it. The input follows at
// once, so a time holds one message to the browser more than the answer took
// (the page keeps a key's event to itself: no listener of the test's sees it).
const arm = (page, quiet = 250) => page.evaluate(quiet => {
  globalThis.answered = new Promise(resolve => {
    const start = performance.now();
    let first = null, last = null, frames = 0;
    const times = [];
    const done = () => { observer.disconnect(); resolve(first === null ? null : { first: first - start, settled: last - start, frames, times }); };
    let timer = setTimeout(done, 15_000);
    const observer = new MutationObserver(() => {
      last = performance.now();
      first ??= last;
      frames++;
      times.push(Math.round(last - start));
      clearTimeout(timer);
      timer = setTimeout(done, quiet);
      if (last - first > 8000) done();
    });
    observer.observe(document.documentElement, { attributes: true, attributeFilter: ["data-frame-sequence"] });
  });
}, quiet);
const answered = page => page.evaluate(() => answered);
const ms = value => value === null ? "no frame" : `${value.first.toFixed(0)} ms (settled ${value.settled.toFixed(0)} ms, ${value.frames} frames)` +
  (process.env.FRAMES && value.frames > 5 ? ` at ${value.times.join(" ")}` : "");
// A program's start is over when no frame has come for a second.
const starting = 1000;
async function key(page, name, quiet) {
  await arm(page, quiet);
  await page.keyboard.press(name);
  return answered(page);
}
async function click(page, x, y, quiet) {
  await page.mouse.move(...await at(page, x, y));
  await delay(600);
  await arm(page, quiet);
  await page.mouse.down();
  await delay(120);
  await page.mouse.up();
  return answered(page);
}
const frameSequence = page => page.evaluate(() => Number(document.documentElement.dataset.frameSequence ?? 0));
// The median of five.
async function median(measure) {
  const values = [];
  for (let run = 0; run < 5; run++) { values.push(await measure()); await delay(500); }
  return values.filter(Boolean).sort((a, b) => a.first - b.first)[2] ?? null;
}

// DOLLY_WINDOW=1 measures Chromium in a window of its own on DISPLAY, drawn by the GPU.
for (const browser of browsers) await demoTest("desktop latency", { image: "desktop", timeout: 900_000, browser,
  webgpu: process.env.DOLLY_WINDOW ? "window" : false }, async ({ open }) => {
  const { page } = await open({ prompt: null, policy: { rules: [] }, viewport: { width: 1600, height: 900 } });
  await page.waitForFunction(() => __dolly.transport.graphicsActive() && document.querySelector("#display").width === 1600, null, { timeout: 120_000, polling: 100 });
  await delay(6000);
  const say = (what, value) => console.log(`desktop ${browser}: ${what}: ${ms(value)}`);
  await page.mouse.move(...await at(page, 800, 700));
  await delay(1000);

  // The pointer over the bare wallpaper: a move's first frame, and the frames
  // a second of moves costs. Where the page draws the pointer there is none.
  await arm(page);
  await page.mouse.move(...await at(page, 820, 720));
  say("a pointer move over the wallpaper", await answered(page));
  const before = await frameSequence(page), swept = performance.now();
  for (let step = 1; step <= 60; step++) { await page.mouse.move(...await at(page, 820 + step * 8, 720)); await delay(16); }
  console.log(`desktop ${browser}: a second of pointer moves over the wallpaper: ${await frameSequence(page) - before} frames in ${((performance.now() - swept) / 1000).toFixed(1)} s`);
  await page.mouse.move(...await at(page, 800, 700));
  await delay(500);

  say("the menu, Super+Space", await key(page, "Meta+Space"));
  await page.keyboard.press("ArrowDown");
  await delay(300);
  say("a menu's next item, Down", await median(() => key(page, "ArrowDown")));
  await page.mouse.click(...await at(page, 1300, 800));
  await delay(1000);

  say("Ghostty's start, Super+Enter", await key(page, "Meta+Enter", starting));
  await delay(3000);
  // Nothing happens for six seconds: the frames are the clock's (one a second)
  // and whatever else redraws unasked.
  const idle = await frameSequence(page);
  await delay(6000);
  console.log(`desktop ${browser}: six idle seconds with Ghostty focused: ${await frameSequence(page) - idle} frames`);
  say("a key in Ghostty", await median(() => key(page, "e")));
  await page.keyboard.press("Control+c");
  await delay(500);
  await page.keyboard.type("ls -la /usr/bin");
  say("a screen of output in Ghostty, ls -la /usr/bin", await key(page, "Enter"));

  // A drag of Ghostty's title bar, a step every 16 ms for a second.
  await page.mouse.move(...await at(page, 300, 37));
  await delay(500);
  await page.mouse.down();
  const frames = await frameSequence(page), started = performance.now();
  for (let step = 1; step <= 60; step++) { await page.mouse.move(...await at(page, 300 + step * 5, 37 + step * 2)); await delay(16); }
  const seconds = (performance.now() - started) / 1000, dragged = await frameSequence(page) - frames;
  await page.mouse.up();
  console.log(`desktop ${browser}: a drag of Ghostty's window: ${dragged} frames in ${seconds.toFixed(1)} s (${(dragged / seconds).toFixed(0)}/s)`);
  await delay(1500);

  say("Mousepad's start, the taskbar's editor", await click(page, 215, 11, starting));
  await delay(4000);
  say("a key in Mousepad", await median(() => key(page, "e")));
  say("PCManFM's start, the taskbar's files", await click(page, 160, 11, starting));
  await delay(4000);
  say("amy-gui's start, Super+P", await key(page, "Meta+p", starting));
  await delay(4000);
  await page.screenshot({ path: new URL("../../../build/desktop-evidence/", import.meta.url).pathname + `${browser}-latency.png` });
});
