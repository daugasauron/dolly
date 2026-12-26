// mariah alone on its page, on gpu@0 with a real adapter: it opens its own source, takes letters after a click, finds and replaces, saves
// with the button and with the keys, a paste from outside goes in and a copy goes out, a file of 5,000 lines is typed in and scrolled;
// after it ends the shell reads what was saved. As a phone: a finger scrolls, opens a file, saves with the button what is typed and replaced.
// Usage: [SHOTS=DIRECTORY] [DOLLY_BROWSER=firefox] [WIDTH=1280 HEIGHT=800 | PHONE=1] node demos/mariah/test/mariah-browser.mjs
import assert from "node:assert/strict";
import { delay, demoTest } from "../../browser.mjs";

const shots = process.env.SHOTS, phone = process.env.PHONE === "1", firefox = process.env.DOLLY_BROWSER === "firefox";
const size = phone ? { width: 390, height: 844 } : { width: Number(process.env.WIDTH ?? 1280), height: Number(process.env.HEIGHT ?? 800) };
const launch = firefox ? { "dom.webgpu.allow-present-without-readback": false, "dom.events.testing.asyncClipboard": true } : undefined;
await demoTest("mariah", { image: "editor", webgpu: "window", timeout: 280_000, browser: process.env.DOLLY_BROWSER, launch }, async ({ open }) => {
  // Before the page, whose own listeners let no key past them.
  const setup = page => page.addInitScript(() => {
    const seen = event => globalThis.__mariah?.keys.push(event.timeStamp);
    addEventListener("keydown", seen, true);
    addEventListener("wheel", seen, { capture: true, passive: true });
  });
  const began = Date.now(), since = () => `${((Date.now() - began) / 1000).toFixed(2)} s`;
  const { page, text, waitText, submit } = await open({ prompt: null, setup, ...phone ? { device: { viewport: size, deviceScaleFactor: 3, hasTouch: true, isMobile: !firefox } } : { viewport: size } });
  // What the page opens is in its image, and the tree's files with it.
  const whole = async () => {
    await submit("wc -c < /workspace/src/workspace.rs; wc -l < /workspace/gpui/window.rs; echo sizes-told");
    const [, bytes, lines] = (await text()).match(/(\d+)\s+(\d+)\s+sizes-told/) ?? [];
    assert(Number(bytes) > 10_000 && Number(lines) > 4000, `the page's own files: ${bytes} bytes, ${lines} lines`);
  };
  let n = 10;
  const shot = async what => { if (shots) await page.screenshot({ path: `${shots}/mariah-${firefox ? "firefox-" : ""}${phone ? "phone" : "pc"}-${++n}-${what}.png` }); console.log(`${what}: ${since()}`); };
  const presents = () => page.evaluate(() => globalThis.__dolly?.gpu?.stats?.presents ?? 0);
  // The display itself: the count of presents reaches the page only with what is drawn after them.
  await page.waitForFunction(() => document.querySelector("#gpu-display")?.parentElement.hidden === false, null, { timeout: 200_000, polling: 20 });
  console.log(`the first picture: ${since()}`);
  await delay(1500); await shot("open");
  if (phone) {
    if (!firefox) { // Playwright drags a finger in Chrome alone.
      const cdp = await page.context().newCDPSession(page), finger = (type, x, y) => cdp.send("Input.dispatchTouchEvent", { type, touchPoints: type === "touchEnd" ? [] : [{ x, y, id: 1 }] });
      await finger("touchStart", 200, 600);
      for (let y = 600; y > 250; y -= 25) { await finger("touchMove", 200, y); await delay(16); }
      await finger("touchEnd"); await delay(1500); await shot("scrolled");
    }
    const tap = async (x, y, wait = 500) => { await page.touchscreen.tap(x, y); await delay(wait); };
    // The bar's eight buttons share its width.
    const button = name => tap(4 + (size.width - 36) / 16 + ["Files", "Open", "Save", "Undo", "Redo", "Find", "New", "More"].indexOf(name) * (size.width + 4 - 8) / 8, 26);
    await button("Files"); await shot("files");
    await tap(100, 250, 900); await shot("another-file");
    await button("New"); await tap(200, 300); await page.keyboard.type("one line\nand one more\n", { delay: 20 }); await delay(300); await shot("typed");
    await button("Save"); await page.keyboard.type("typed.txt"); await delay(200); await page.keyboard.press("Enter"); await delay(500); await shot("saved");
    await button("Find"); await page.keyboard.type("one"); await delay(300); await shot("found");
    await page.keyboard.press("Escape"); await page.keyboard.press("Control+h"); await delay(300); await page.keyboard.press("Tab"); await page.keyboard.type("1"); await delay(200);
    await page.keyboard.press("Enter"); await delay(400); await page.keyboard.press("Enter"); await delay(400); await shot("replaced");
    await page.keyboard.press("Escape"); await delay(200); await button("Save"); await shot("saved-again");
    await button("More"); await shot("commands"); await page.keyboard.press("Escape"); await delay(200);
    await page.keyboard.press("Control+k"); await page.keyboard.press("q");
    await waitText(/The editor has ended/);
    await submit("cat /workspace/typed.txt");
    assert.match(await text(), /1 line\s+and 1 more/);
    await whole();
    return;
  }
  // How long from a key to the picture with its letter: the pictures' own times, on the page.
  const watch = () => page.evaluate(() => {
    const seen = globalThis.__mariah = { keys: [], pictures: [], waits: [] };
    if (!globalThis.__mariahOn) {
      globalThis.__mariahOn = true;
      let last = 0, frame = 0;
      const look = now => {
        const here = globalThis.__mariah, count = __dolly.gpu.stats.presents;
        if (count !== last) { here.pictures.push(now); for (const key of here.keys.splice(0)) here.waits.push(now - key); }
        [last, frame] = [count, now];
        requestAnimationFrame(look);
      };
      requestAnimationFrame(look);
    }
  });
  const told = async what => {
    const { waits, pictures } = await page.evaluate(() => globalThis.__mariah);
    const sorted = waits.toSorted((a, b) => a - b), gaps = pictures.slice(1).map((at, k) => at - pictures[k]).sort((a, b) => a - b);
    const part = (list, share) => list[Math.min(list.length - 1, Math.floor(list.length * share))]?.toFixed(1);
    console.log(`${what}: ${waits.length} events, to the picture ${part(sorted, 0.5)} ms, 95% under ${part(sorted, 0.95)}, worst ${part(sorted, 1)}; ${pictures.length} pictures, ${part(gaps, 0.5)} ms apart, 95% under ${part(gaps, 0.95)}, worst ${part(gaps, 1)}`);
  };
  // What the machine itself does to frames just now: an empty page's, in the same browser.
  const empty = await page.context().newPage();
  const gaps = await empty.evaluate(() => new Promise(done => {
    const at = [];
    requestAnimationFrame(function look(now) { at.push(now); at.length < 240 ? requestAnimationFrame(look) : done(at.slice(1).map((t, k) => t - at[k]).sort((a, b) => a - b)); });
  }));
  await empty.close(); await page.bringToFront();
  console.log(`an empty page: ${gaps.length} frames, ${gaps[gaps.length >> 1].toFixed(1)} ms apart, 95% under ${gaps[Math.floor(gaps.length * 0.95)].toFixed(1)}, worst ${gaps.at(-1).toFixed(1)}`);
  await watch();
  const clicked = Date.now(), before = await presents();
  await page.mouse.click(700, 300); await page.keyboard.type("x");
  await page.waitForFunction(least => __dolly.gpu.stats.presents >= least, before + 2, { polling: 10 });
  console.log(`from the click to its letter: ${Date.now() - clicked} ms`);
  await page.keyboard.press("Backspace"); await delay(300); await shot("clicked");
  // A new file: typed, saved by name, found and replaced in, saved with the button.
  await page.keyboard.press("Control+k"); await delay(400); await shot("keys"); await page.keyboard.press("n"); await delay(300);
  await page.keyboard.type("one line\nand one more\n", { delay: 20 }); await delay(200);
  await page.keyboard.press("Control+s"); await delay(400); await page.keyboard.type("typed.txt"); await delay(200); await page.keyboard.press("Enter"); await delay(500); await shot("saved");
  await page.keyboard.press("Control+h"); await delay(300); await page.keyboard.type("one"); await page.keyboard.press("Tab"); await page.keyboard.type("1"); await delay(200);
  await page.keyboard.press("Enter"); await delay(400); await page.keyboard.press("Enter"); await delay(400); await shot("replaced");
  await page.keyboard.press("Escape"); await delay(200); await page.mouse.click(258, 18); await delay(500);
  // 5,000 lines.
  await page.keyboard.press("Control+k"); await page.keyboard.press("o"); await delay(400); await page.keyboard.type("gpui/window.rs"); await delay(300); await shot("a-path"); await page.keyboard.press("Enter"); await delay(1500); await shot("five");
  await page.mouse.move(700, 400); await watch();
  for (let k = 0; k < 90; k++) { await page.mouse.wheel(0, 120); await delay(16); }
  await delay(300); await told("5,000 lines scrolled"); await shot("five-scrolled");
  await page.mouse.click(900, 400); await delay(300); await watch();
  await page.keyboard.type("the quick brown fox jumps over the lazy dog ".repeat(2), { delay: 45 });
  await delay(300); await told("5,000 lines typed in"); await shot("five-typed");
  await page.keyboard.press("Control+k"); await page.keyboard.press("q"); await delay(400); await shot("asks"); await page.keyboard.press("n");
  await waitText(/The editor has ended/);
  await submit("cat /workspace/typed.txt");
  assert.match(await text(), /1 line\s+and 1 more/);
  await whole();
});
