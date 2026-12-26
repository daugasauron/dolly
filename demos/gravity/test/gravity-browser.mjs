// The city of its engine's source, on gpu@0 with a real adapter: gravity is turned by its button and the engine compiled in the tab, the
// eye looks and moves, the city falls and stands again, and the pictures go on through all of it; SHOTS keeps them, for the eye.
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
  // The picture, small, to see whether it is another one.
  const look = async () => page.evaluate(async png => {
    const picture = await createImageBitmap(await (await fetch(`data:image/png;base64,${png}`)).blob()), canvas = new OffscreenCanvas(64, 64);
    canvas.getContext("2d").drawImage(picture, 0, 0, 64, 64);
    return [...canvas.getContext("2d").getImageData(0, 0, 64, 64).data].filter((_, i) => i % 4 === 1);
  }, (await page.screenshot()).toString("base64"));
  const apart = (a, b) => a.reduce((sum, v, i) => sum + Math.abs(v - b[i]), 0) / a.length;
  const shot = async what => { if (shots) await page.screenshot({ path: `${shots}/gravity-${browser}-${phone ? "phone" : "pc"}-${++n}-${what}.png` }); console.log(`${what}: ${since()}`); };
  const finger = phone && await hand(browser, page), press = point => phone ? finger.tap(point) : page.mouse.click(...point);
  const box = async () => page.locator("#display").boundingBox();
  const presents = () => page.evaluate(() => __dolly.gpu.stats.presents);
  const pace = async what => {
    const from = await presents();
    const beats = await page.evaluate(() => new Promise(done => { let n = 0; const end = performance.now() + 3000; const beat = now => now < end ? (n++, requestAnimationFrame(beat)) : done(n); requestAnimationFrame(beat); }));
    console.log(`${what}: ${((await presents() - from) / 3).toFixed(0)} pictures a second, of the page's ${(beats / 3).toFixed(0)}`);
  };
  const gravity = async () => { const { x, y, width, height } = await box(); await press([x + width / 2, y + height - (phone ? 50 : 56)]); };
  try {
    await page.waitForFunction(() => globalThis.__dolly?.gpu?.stats?.presents > 0, null, { timeout: 120_000, polling: 20 });
    console.log(`the first picture: ${since()}`);
    await delay(1000); await shot("first");
    await delay(2000); await pace("standing"); await shot("city");
    const stands = await look();
    await gravity(); await delay(1500); await shot("turned"); await pace("rising"); await shot("rises"); await delay(6000); await shot("at-the-sky");
    const risen = await look();
    assert(apart(stands, risen) > 8, `the city did not rise: ${apart(stands, risen).toFixed(1)}`);
    await gravity(); await delay(4000); await shot("falls"); await delay(4000); await shot("lies");
    assert(apart(risen, await look()) > 8, "the city did not fall");
    await delay(14_000); await shot("stands-again");
    const { x, y, width, height } = await box(), middle = [x + width / 2, y + height * 0.45];
    const before = await look();
    if (phone) {
      await finger.fingers("touchStart", [middle]);
      for (let i = 1; i <= 8; i++) { await finger.fingers("touchMove", [[middle[0] + i * 15, middle[1]]]); await delay(20); }
      await finger.fingers("touchEnd", [[middle[0] + 120, middle[1]]]);
    } else {
      await page.mouse.move(...middle); await page.mouse.down({ button: "right" }); await page.mouse.move(middle[0] + 80, middle[1], { steps: 12 }); await page.mouse.up({ button: "right" });
    }
    await delay(800); await shot("looked");
    const looked = await look();
    assert(apart(before, looked) > 4, "the eye did not look");
    if (!phone) {
      await page.keyboard.down("w"); await delay(1500); await page.keyboard.up("w"); await delay(600); await shot("walked");
      const walked = await look();
      assert(apart(looked, walked) > 4, "W did not move the eye");
      for (let i = 0; i < 6; i++) { await page.mouse.wheel(0, -120); await delay(80); }
      await delay(800); await shot("nearer");
      assert(apart(walked, await look()) > 4, "the wheel did not bring it nearer");
      const held = () => page.evaluate(() => document.pointerLockElement !== null);
      await page.mouse.click(...middle); await delay(800);
      assert(await held(), "a click on the city did not take the cursor");
      const taken = await look();
      await page.mouse.move(middle[0] - 200, middle[1], { steps: 10 }); await delay(700); await shot("taken");
      assert(apart(taken, await look()) > 2, "the taken cursor did not look");
    }
    // Turned once more, on a PC by a click with the taken cursor: a city that lies still draws nothing by itself.
    const counted = await presents();
    if (phone) await gravity(); else await page.mouse.click(...middle);
    await delay(6000); await shot("turned-again");
    assert(await presents() > counted + 60, `only ${await presents() - counted} pictures came after another turn`);
  } catch (error) { await shot("failed"); console.log((await text().catch(() => "")).slice(0, 1500)); throw error; }
});
