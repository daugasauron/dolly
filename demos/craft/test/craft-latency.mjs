// How fast the Craft apps answer, printed and not judged (tasks/20261205-022007-craft-perf): each
// on its own page, its first frame after the page's load, then from an input to the first frame
// after it and to the last before a quiet quarter second, the median of seven: a click, a key that
// moves, a character typed (into a cell, a paragraph, a slide's text), a notch of the wheel, the
// pointer onto the content; and the frames of 90 characters typed 30 ms apart and of five idle
// seconds. A frame is gpu@0's on the page (the SUBMIT it reports); DESKTOP=1 measures GridCraft in
// a maximized window of the desktop image instead, by display@0's frames. An input's time is its
// event's for the pointer and the wheel (Chrome dispatches the wheel a display frame later), and
// when it is sent for a key, which the page keeps to itself. In Chrome on the GPU (DISPLAY) or the
// installed Firefox, as the apps' tests run them.
// ORIGIN names a server already serving the routes (scripts/serve-checkout.mjs), as of another tree.
// Usage: [DOLLY_BROWSER=firefox] [APPS=gridcraft-sales,wordcraft-handbook,deckcraft-aurora] [DESKTOP=1]
//   [ORIGIN=http://127.0.0.1:PORT] node demos/craft/test/craft-latency.mjs
import { chromium } from "playwright-core";
import { loadavg } from "node:os";
import { launchInstalledFirefox } from "../../../test/browser.mjs";
import { startBrowserServer } from "../../../test/browser-server.mjs";
import { browsers } from "../../browsers.mjs";

const delay = milliseconds => new Promise(resolve => setTimeout(resolve, milliseconds));
const desktop = Boolean(process.env.DESKTOP);
const apps = desktop ? ["gridcraft"] : (process.env.APPS ?? "gridcraft-sales,wordcraft-handbook,deckcraft-aurora").split(",");
// Where each app takes a click that gives it the keys, and what it is typed into after.
const places = {
  gridcraft: { click: [1200, 650], move: "ArrowDown", type: "Digit7", after: "Escape", pointer: [[700, 400], [820, 400]] },
  wordcraft: { first: "Escape", click: [700, 500], start: "Control+End", move: "ArrowLeft", type: "KeyE", pointer: [[600, 400], [900, 400]] },
  deckcraft: { click: [918, 536], start: "Control+End", move: "ArrowLeft", type: "KeyE", pointer: [[600, 300], [900, 300]] },
};

// The frames the page knows of: gpu@0's on the page, display@0's on the desktop.
const frames = page => page.evaluate(desktop => desktop ? Number(document.documentElement.dataset.frameSequence ?? 0)
  : __dolly.gpu.stats?.frames ?? 0, desktop);
// From the input (its event, or now) to the first frame after it, and to the last before quiet
// milliseconds without one; the page is asked on a message loop, not at its animation frames,
// which would hold the pointer's events for a frame.
const arm = (page, quiet = 250) => page.evaluate(({ desktop, quiet }) => {
  const count = () => desktop ? Number(document.documentElement.dataset.frameSequence ?? 0) : __dolly.gpu.stats?.frames ?? 0;
  globalThis.answered = new Promise(resolve => {
    const armed = performance.now(), types = ["pointerdown", "pointermove", "wheel"], seen = count();
    let start = null, first = null, last = null, drawn = 0;
    const input = event => { start ??= event.timeStamp; };
    for (const type of types) addEventListener(type, input, { capture: true });
    const channel = new MessageChannel();
    channel.port1.onmessage = () => {
      const now = performance.now();
      if (count() - seen !== drawn) {
        drawn = count() - seen;
        first ??= now;
        last = now;
      }
      if ((last !== null && now - last > quiet) || now - armed > 15_000) {
        for (const type of types) removeEventListener(type, input, { capture: true });
        const from = start ?? armed;
        resolve(first === null ? null : { first: first - from, settled: last - from, frames: drawn });
      } else channel.port2.postMessage(0);
    };
    channel.port2.postMessage(0);
  });
}, { desktop, quiet });
async function median(act, runs = 7) {
  const values = [];
  for (let run = 0; run < runs; run++) {
    await arm(page);
    await act(run);
    values.push(await page.evaluate(() => answered));
    await delay(300);
  }
  const seen = values.filter(Boolean).sort((a, b) => a.first - b.first);
  return seen[Math.floor(seen.length / 2)] ?? null;
}
const shown = value => value ? `${value.first.toFixed(0)} ms (settled ${value.settled.toFixed(0)} ms, ${value.frames} frames)` : "no frame";
let page;

for (const browserName of browsers) for (const app of apps) {
  const kind = app.replace(/-.*/, ""), place = places[kind], say = (what, value) =>
    console.log(`craft latency ${browserName} ${desktop ? "desktop " : ""}${app}: ${what}: ${typeof value === "string" ? value : shown(value)}`);
  const server = process.env.ORIGIN ? { origin: process.env.ORIGIN, close() {} }
    : await startBrowserServer(new URL("../../..", import.meta.url).pathname, desktop ? "desktop" : app);
  // Firefox hands WebGPU's frames to its compositor without reading them back, which Xvfb does not show.
  const browser = browserName === "firefox"
    ? await launchInstalledFirefox({ "dom.webgpu.allow-present-without-readback": false })
    : await chromium.launch({ channel: "chrome", headless: false,
      args: ["--no-sandbox", "--ozone-platform=x11", "--enable-unsafe-webgpu", "--use-angle=vulkan", "--enable-features=Vulkan,VulkanFromANGLE"] });
  try {
    page = await (await browser.newContext({ viewport: { width: 1600, height: 900 } })).newPage();
    page.setDefaultTimeout(180_000);
    say("load average", loadavg()[0].toFixed(1));
    const loaded = performance.now();
    await page.goto(`${server.origin}/${desktop ? "desktop" : app}/`);
    if (desktop) {
      await page.waitForFunction(() => window.__dolly?.transport?.graphicsActive() && document.querySelector("#display").width === 1600);
      await delay(6000);
      await page.mouse.click(1300, 800);
      await page.keyboard.press("Control+Alt+Enter");
      await delay(4000);
      await page.keyboard.type("amy install gridcraft; gridcraft --sample sales", { delay: 15 });
      await page.keyboard.press("Enter");
      // Its window drawn: the display's frames go quiet for three seconds after the install.
      for (let last = await frames(page), changed = performance.now(), started = changed; performance.now() - changed < 3000 ||
           performance.now() - started < 15_000;) {
        await delay(100);
        const now = await frames(page);
        if (now !== last) [last, changed] = [now, performance.now()];
      }
      await page.keyboard.press("Meta+ArrowUp");
    } else {
      await page.waitForFunction(() => window.__dolly?.gpu?.stats?.frames > 0, null, { polling: 10 });
      say("first frame after the page's load", `${((performance.now() - loaded) / 1000).toFixed(2)} s`);
    }
    await delay(3000);
    const idle = await frames(page);
    await delay(5000);
    say("five idle seconds", `${await frames(page) - idle} frames`);
    if (place.first) { await page.keyboard.press(place.first); await delay(1000); }
    await page.mouse.move(...place.click);
    await delay(500);
    say("a click", await median(() => page.mouse.click(...place.click), 1));
    await delay(800);
    if (place.start) { await page.keyboard.press(place.start); await delay(500); }
    say(`a key, ${place.move}`, await median(() => page.keyboard.press(place.move)));
    say(`a character typed, ${place.type}`, await median(() => page.keyboard.press(place.type)));
    if (place.after) { await page.keyboard.press(place.after); await delay(500); }
    const typed = await frames(page), started = performance.now();
    if (kind !== "gridcraft") await page.keyboard.type("The quick brown fox jumps over the lazy dog. ".repeat(2), { delay: 30 });
    if (kind !== "gridcraft") say("90 characters typed 30 ms apart", `${await frames(page) - typed} frames in ${((performance.now() - started) / 1000).toFixed(1)} s`);
    await page.mouse.move(800, 500);
    await delay(500);
    say("a notch of the wheel", await median(run => page.mouse.wheel(0, run % 2 ? -100 : 100), 5));
    say("the pointer onto the content", await median(run => page.mouse.move(...place.pointer[run % 2])));
  } finally {
    await browser.close();
    await server.close();
  }
}
