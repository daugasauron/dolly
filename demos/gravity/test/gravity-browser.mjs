// The city of its engine's source, on gpu@0 with a real adapter: a click breaks what is under the pointer, which is never locked, the city
// stands whole again after a while, the right button (on a phone a finger) turns the eye, and pictures go on under twenty balls; SHOTS keeps them.
// Usage: [SHOTS=DIRECTORY] [WIDTH=1600 HEIGHT=900 | PHONE=1] node demos/gravity/test/gravity-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest } from "../../browser.mjs";
import { phone as hand } from "../../../test/browser.mjs";

const shots = process.env.SHOTS, phone = process.env.PHONE === "1";
const size = phone ? { width: 390, height: 844 } : { width: Number(process.env.WIDTH ?? 1600), height: Number(process.env.HEIGHT ?? 900) };
for (const browser of browsers) await demoTest("gravity", { image: "gravity", webgpu: "window", browser,
  launch: { chromium: [], firefox: { "dom.webgpu.allow-present-without-readback": false } }[browser], timeout: 280_000 }, async ({ open }) => {
  const began = Date.now(), since = () => `${((Date.now() - began) / 1000).toFixed(2)} s`;
  const { page, text } = await open({ prompt: null, ...phone ? { device: { viewport: size, deviceScaleFactor: 3, hasTouch: true, ...browser === "chromium" && { isMobile: true } } } : { viewport: size } });
  page.on("console", message => console.log(`page: ${message.text().slice(0, 300)}`));
  let n = 10;
  // The picture's green, 64 by 36 of it, and how far two are apart, in all or about a place.
  const look = async () => page.evaluate(async png => {
    const picture = await createImageBitmap(await (await fetch(`data:image/png;base64,${png}`)).blob()), canvas = new OffscreenCanvas(64, 36);
    canvas.getContext("2d").drawImage(picture, 0, 0, 64, 36);
    return [...canvas.getContext("2d").getImageData(0, 0, 64, 36).data].filter((_, i) => i % 4 === 1);
  }, (await page.screenshot()).toString("base64"));
  const apart = (a, b, [u, v] = [0.5, 0.5], wide = 1) => {
    const all = a.map((g, i) => [Math.abs(g - b[i]), i % 64 / 64 - u, Math.floor(i / 64) / 36 - v]).filter(([, x, y]) => Math.abs(x) < wide && Math.abs(y) < wide);
    return all.reduce((sum, [d]) => sum + d, 0) / all.length;
  };
  const shot = async what => { if (shots) await page.screenshot({ path: `${shots}/gravity-${browser}-${phone ? "phone" : "pc"}-${++n}-${what}.png` }); console.log(`${what}: ${since()}`); };
  const finger = phone && await hand(browser, page), press = point => phone ? finger.tap(point) : page.mouse.click(...point);
  const box = async () => page.locator("#display").boundingBox();
  const presents = () => page.evaluate(() => __dolly.gpu.stats.presents);
  const pace = async what => {
    const from = await presents();
    const beats = await page.evaluate(() => new Promise(done => { let n = 0; const end = performance.now() + 3000; const beat = now => now < end ? (n++, requestAnimationFrame(beat)) : done(n); requestAnimationFrame(beat); }));
    console.log(`${what}: ${((await presents() - from) / 3).toFixed(0)} pictures a second, of the page's ${(beats / 3).toFixed(0)}`);
  };
  const at = async ([u, v]) => { const { x, y, width, height } = await box(); return [x + width * u, y + height * v]; };
  const held = () => page.evaluate(() => document.pointerLockElement !== null);
  const turn = async by => {
    const [x, y] = await at([0.5, 0.45]);
    if (phone) {
      await finger.fingers("touchStart", [[x, y]]);
      for (let i = 1; i <= 8; i++) { await finger.fingers("touchMove", [[x + i * by / 8, y]]); await delay(20); }
      await finger.fingers("touchEnd", [[x + by, y]]);
    } else {
      await page.mouse.move(x, y); await page.mouse.down({ button: "right" }); await page.mouse.move(x + by, y, { steps: 12 }); await page.mouse.up({ button: "right" });
    }
    await delay(1000);
  };
  try {
    await page.waitForFunction(() => globalThis.__dolly?.gpu?.stats?.presents > 0, null, { timeout: 120_000, polling: 20 });
    console.log(`the first picture: ${since()}`);
    await delay(1000); await shot("first");
    await delay(3000); await pace("standing");
    const before = await look();
    await turn(phone ? 40 : 60); await shot("turned");
    const whole = await look();
    assert(apart(before, whole) > 4, "the eye did not turn");
    await turn(phone ? -40 : -60);
    const stands = await look(), place = [0.5, 0.42];
    await press(await at(place)); await delay(1200); await shot("struck");
    assert(!await held(), "a click took the pointer");
    const struck = await look(), there = apart(stands, struck, place, 0.1), elsewhere = apart(stands, struck, [0.1, 0.9], 0.1);
    assert(there > 6 && there > 3 * elsewhere, `the shot broke nothing where it was aimed: ${there.toFixed(1)} there, ${elsewhere.toFixed(1)} elsewhere`);
    await delay(16_000); await shot("stands-again");
    const again = apart(stands, await look(), place, 0.1);
    assert(again < there / 2, `the city did not stand again: ${again.toFixed(1)} of ${there.toFixed(1)}`);
    for (let i = 0; i < 20; i++) { await press(await at([0.35 + i * 7 % 20 * 0.015, 0.32 + i * 3 % 10 * 0.025])); await delay(60); }
    await pace("twenty balls"); await shot("twenty");
    assert(!await held(), "a click took the pointer");
    await delay(17_000); await shot("whole");
    if (!phone) {
      const near = await look();
      await page.mouse.move(...await at([0.5, 0.45])); await page.mouse.down(); await delay(1500); await shot("held"); await page.mouse.up(); await delay(700); await shot("large");
      for (let i = 0; i < 6; i++) { await page.mouse.wheel(0, -120); await delay(80); }
      await delay(800); await shot("nearer");
      const wheeled = await look();
      assert(apart(near, wheeled) > 4, "the wheel did not bring it nearer");
      await page.keyboard.down("s"); await delay(1000); await page.keyboard.up("s"); await delay(600);
      assert(apart(wheeled, await look()) > 4, "S did not move the eye");
    }
  } catch (error) { await shot("failed"); console.log((await text().catch(() => "")).slice(0, 1500)); throw error; }
});
