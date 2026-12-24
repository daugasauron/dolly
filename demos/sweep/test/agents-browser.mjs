// Ten agents at work in one repository, their record played in the city of its files, on gpu@0 with a real adapter; then a line
// written by hand is followed like any other, and a word is searched for among them. Pictures go to SHOTS.
// Usage: [DOLLY_BROWSER=firefox] [SHOTS=DIRECTORY] [PHONE=1] node demos/sweep/test/agents-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest } from "../../browser.mjs";

const shots = process.env.SHOTS, phone = process.env.PHONE;
const size = phone ? { width: 412, height: 915 } : { width: 2560, height: 1440 };
for (const browser of browsers) await demoTest(`agents${phone ? " on a phone's screen" : ""}`, { image: "agents", webgpu: "window", browser,
  launch: { chromium: [], firefox: { "dom.webgpu.allow-present-without-readback": false } }[browser], timeout: 400_000 }, async ({ open }) => {
  const began = Date.now();
  const { page } = await open({ prompt: null, ...phone ? { device: { viewport: size, deviceScaleFactor: 2.625, hasTouch: true, isMobile: browser === "chromium" } } : { viewport: size } });
  page.on("console", message => console.log(`page: ${message.text()}`));
  const shot = async what => { if (shots) await page.screenshot({ path: `${shots}/agents-${browser}${phone ? "-phone" : ""}-${what}.png` }); };
  const presents = () => page.evaluate(() => __dolly.gpu.stats.presents);
  try {
    await page.waitForFunction(() => globalThis.__dolly?.gpu?.stats?.presents > 5, null, { timeout: 180_000, polling: 100 });
    console.log(`from the link to the city: ${Date.now() - began} ms`);
    await delay(12_000);
    await shot("1-early");
    const before = await presents(), at = performance.now();
    await delay(20_000);
    console.log(`at work: ${((await presents() - before) / (performance.now() - at) * 1000).toFixed(1)} frames a second`);
    await shot("2-at-work");
    await delay(28_000);
    await shot("3-later");
    await page.keyboard.type("requestAnimationFrame", { delay: 60 });
    await delay(2600);
    await shot("4-search");
    await page.keyboard.press("Escape");
    assert.ok(await presents() > 200, "the agents are drawn as they move");
    await page.keyboard.press("Control+c");
    await delay(2500);
    await shot("5-numbers");
    console.log("gpu", JSON.stringify(await page.evaluate(() => ({ width: __dolly.gpu.width, height: __dolly.gpu.height, ...__dolly.gpu.stats }))));
  } catch (error) { await shot("failed"); throw error; }
});
