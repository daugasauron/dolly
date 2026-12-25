// The city of its engine's source, on gpu@0 with a real adapter: lines are changed by presses and compiled in the tab, an engine that
// crashes among them, bricks are thrown, and the pictures go on through all of it; SHOTS keeps them, for the eye.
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
  const shot = async what => { if (shots) await page.screenshot({ path: `${shots}/gravity-${phone ? "phone" : "pc"}-${++n}-${what}.png` }); console.log(`${what}: ${since()}`); };
  const finger = phone && await hand(browser, page), press = point => phone ? finger.tap(point) : page.mouse.click(...point);
  const at = phone ? { up: [80, 719], planet: [140, 729], ball: [62, 775] } : { up: [65, 858], ice: [160, 858], planet: [473, 858], pointer: [569, 858], ball: [677, 858], was: [770, 858] };
  try {
    await page.waitForFunction(() => globalThis.__dolly?.gpu?.stats?.presents > 0, null, { timeout: 120_000, polling: 20 });
    console.log(`the first picture: ${since()}`);
    await delay(1000); await shot("first");
    await delay(5000); await shot("city");
    await press(at.up); await delay(2000); await shot("up-2-s"); await delay(4000); await shot("up-6-s"); await delay(4000); await shot("up-10-s");
    await press(phone ? [at.up[0], 685] : at.up); await delay(6000); await shot("down-6-s"); await delay(6000); await shot("down-12-s");
    if (!phone) { await press(at.pointer); await delay(6000); await shot("crashed"); }
    await press(phone ? [154, 775] : at.was); await delay(1200); await shot("back-1-s"); await delay(7000); await shot("as-it-was");
    if (!phone) {
      await page.mouse.move(500, 480);
      for (let i = 0; i < 3; i++) { await page.keyboard.press("Space"); await delay(600); }
      await shot("balls"); await delay(2500); await shot("balls-later");
      await press(at.ice); await delay(5000); await shot("ice"); await page.keyboard.press("Escape"); await delay(4000); await shot("ice-9-s");
      await press(at.was); await delay(7000); await press(at.planet); await delay(1500); await shot("planet-1-s"); await delay(1500); await shot("planet-3-s"); await delay(3000); await shot("planet-6-s"); await delay(8000); await shot("planet-14-s");
    }
    const presents = () => page.evaluate(() => __dolly.gpu.stats.presents), before = await presents();
    if (phone) { await press(at.planet); await delay(1500); await shot("planet-1-s"); await delay(1500); await shot("planet-3-s"); await delay(3000); await shot("planet-6-s"); await delay(8000); await shot("planet-14-s"); await press([154, 775]); await delay(8000); await page.touchscreen.tap(195, 430); await delay(3000); await shot("a-brick"); }
    await press(phone ? [62, 378] : at.ball); await delay(1500);
    assert(await presents() > before + 5, "no picture came after all that");
  } catch (error) { await shot("failed"); console.log((await text().catch(() => "")).slice(0, 1500)); throw error; }
});
