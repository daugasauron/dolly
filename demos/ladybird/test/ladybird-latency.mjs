// How fast Ladybird answers, printed and not judged, as demos/desktop/test/desktop-latency.mjs
// measures Ghostty and amy-gui: from an input sent to the page to the display's next frame, and to
// the frame that makes the answer whole (the last that follows another within 40 ms). In the
// ladybird-browser image, its window on the page; with DESKTOP=1 in the desktop image, its X window,
// started by Ctrl+Alt+B. Each: slopshare.dev's first load (the window's home page), a key in the
// address bar, an address typed (a page load), a link's click, a wheel's notch over a long page.
// Usage: [DOLLY_BROWSER=firefox] [DESKTOP=1] node demos/ladybird/test/ladybird-latency.mjs
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, framePoint } from "../../browser.mjs";

const desktop = Boolean(process.env.DESKTOP);
const long = `<!DOCTYPE html><title>Long</title><body style="margin: 0; background: #262626; color: #e8e3d7; font: 16px monospace">` +
  Array.from({ length: 400 }, (_, line) => `<p style="margin: 0; padding: 4px 8px; background: hsl(${line * 37 % 360} 40% 30%)">line ${line}</p>`).join("");
const pages = {
  "short.html": `<!DOCTYPE html><title>Short</title><body style="margin: 0; background: #2050c0">
    <a href="long.html" style="display: block; width: 600px; height: 200px; background: #e06010">long</a>`,
  "long.html": long,
};
async function serveSite(request, response, path, headers) {
  const [, name] = path.match(/^\/fixture\/ladybird-latency\/(.*)$/) ?? [];
  if (!(name in pages)) return false;
  response.writeHead(200, { ...headers, "content-type": "text/html", "access-control-allow-origin": "*" });
  response.end(pages[name]);
  return true;
}

// Starts the page's clock; the display's frames stop it.
const arm = (page, quiet = 250) => page.evaluate(quiet => {
  globalThis.answered = new Promise(resolve => {
    const start = performance.now(), times = [];
    let first = null, last = null;
    const done = () => { observer.disconnect(); resolve(first === null ? null : { first: first - start, settled: last - start, frames: times.length, times }); };
    // No frame in 10 s is no answer: the desktop's clock draws one a minute.
    let timer = setTimeout(done, 10_000);
    const observer = new MutationObserver(() => {
      last = performance.now();
      first ??= last;
      times.push(Math.round(last - start));
      clearTimeout(timer);
      timer = setTimeout(done, quiet);
      if (last - first > 20_000) done();
    });
    observer.observe(document.documentElement, { attributes: true, attributeFilter: ["data-frame-sequence"] });
  });
}, quiet);
const answered = page => page.evaluate(() => answered);
const whole = times => times.reduce((end, time, index) => index && time - times[index - 1] > 40 ? end : time, times[0]);
const ms = value => value === null ? "no frame" : `${value.first.toFixed(0)} ms${value.least === undefined ? "" : ` (least ${value.least.toFixed(0)})`}, ` +
  `whole at ${value.whole ?? whole(value.times)} ms (settled ${value.settled.toFixed(0)} ms, ${value.frames} frames)`;
async function median(measure, runs = 9) {
  const values = [];
  for (let run = 0; run < runs; run++) { values.push(await measure()); await delay(500); }
  const answers = values.filter(Boolean).sort((a, b) => a.first - b.first), middle = answers[answers.length >> 1];
  return middle ? { ...middle, least: answers[0].first, whole: answers.map(answer => whole(answer.times)).sort((a, b) => a - b)[answers.length >> 1] } : null;
}

for (const browser of browsers) await demoTest("ladybird latency", { image: desktop ? "desktop" : "ladybird-browser", timeout: 1_200_000,
  browser, server: { handle: serveSite } }, async ({ open, server }) => {
  const { page } = await open({ prompt: null, viewport: desktop ? { width: 1600, height: 900 } : { width: 1280, height: 800 } });
  const say = (what, value) => console.log(`ladybird ${desktop ? "on X" : "on the page"} ${browser}: ${what}: ${ms(value)}`);
  await page.waitForFunction(() => __dolly.transport.graphicsActive(), null, { timeout: 120_000, polling: 100 });
  // Where the address bar and the page are in the frame (on X, its window maximized).
  // body is on the short page's link, and then on the long page.
  const { bar, body } = desktop ? { bar: [800, 53], body: [300, 190] } : { bar: [640, 22], body: [300, 150] };
  if (desktop) {
    await delay(15_000);
    await page.mouse.move(...await framePoint(page, 800, 600));
    await arm(page, 2000);
    await page.keyboard.press("Control+Alt+b");
    say("its start and home page, Ctrl+Alt+B", await answered(page));
    // Maximized, under the taskbar.
    await page.keyboard.press("Control+Alt+f");
  } else {
    // The window's start and its home page: the frames until two quiet seconds.
    await arm(page, 2000);
    say("its home page from the window's first frame", await answered(page));
  }
  await delay(3000);
  const click = async (x, y) => {
    await page.mouse.move(...await framePoint(page, x, y));
    await delay(300);
    await page.mouse.down();
    await delay(80);
    await page.mouse.up();
  };
  const go = async address => {
    await click(...bar);
    await delay(500);
    await page.keyboard.press("Control+a");
    // X maps keys, not characters: a colon is Shift and its key there.
    for (const character of address) await page.keyboard.press(character === ":" ? "Shift+Semicolon" : character);
    await arm(page, 1000);
    await page.keyboard.press("Enter");
    return answered(page);
  };
  await click(...bar);
  await delay(500);
  say("a key in the address bar", await median(async () => { await arm(page); await page.keyboard.press("e"); return answered(page); }));
  const short = `${server.origin}/fixture/ladybird-latency/short.html`;
  say("a page load, an address typed", await go(short));
  await delay(2000);
  say("the same page again (cached)", await go(short));
  await delay(2000);
  await page.mouse.move(...await framePoint(page, ...body));
  await delay(500);
  await arm(page, 1000);
  await page.mouse.down();
  await delay(80);
  await page.mouse.up();
  say("a link's click, the long page", await answered(page));
  await delay(3000);
  await page.mouse.move(...await framePoint(page, ...body));
  say("a wheel's notch down the long page", await median(async () => { await arm(page); await page.mouse.wheel(0, 100); return answered(page); }));
  say("a wheel's notch up", await median(async () => { await arm(page); await page.mouse.wheel(0, -100); return answered(page); }));
  // Five notches in a second, as a hand scrolls.
  const before = await page.evaluate(() => Number(document.documentElement.dataset.frameSequence ?? 0)), started = performance.now();
  for (let notch = 0; notch < 10; notch++) { await page.mouse.wheel(0, 100); await delay(100); }
  await delay(500);
  console.log(`ladybird ${desktop ? "on X" : "on the page"} ${browser}: ten notches in a second: ` +
    `${await page.evaluate(() => Number(document.documentElement.dataset.frameSequence ?? 0)) - before} frames in ${((performance.now() - started) / 1000).toFixed(1)} s`);
});
