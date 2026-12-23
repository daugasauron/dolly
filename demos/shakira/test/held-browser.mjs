// The room behind a phone's glass: its page asks when the room is first shown, and after Allow the picture is
// another when the phone is turned, by DevTools' orientation in Chromium and dispatched events in Firefox, not a hand.
// After No, and while flat, nothing listens. Pictures go to SHOTS.
// Usage: [DOLLY_BROWSER=firefox] [SHOTS=DIRECTORY] node demos/shakira/test/held-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest } from "../../browser.mjs";

const shots = process.env.SHOTS, soft = process.env.SOFT;
for (const browser of browsers) await demoTest("shakira held", { image: "shakira", webgpu: soft ? true : "window", browser, timeout: 300_000 }, async ({ open }) => {
  const { page } = await open({ prompt: null, device: { viewport: { width: 412, height: 915 }, deviceScaleFactor: soft ? 1 : 2.625, hasTouch: true, isMobile: browser === "chromium" } });
  page.on("console", message => console.log(`page: ${message.text()}`));
  const picture = async name => page.screenshot(shots ? { path: `${shots}/held-${browser}-${name}.png` } : {});
  const cdp = browser === "chromium" && await page.context().newCDPSession(page);
  const hold = (alpha, beta, gamma) => cdp ? cdp.send("DeviceOrientation.setDeviceOrientationOverride", { alpha, beta, gamma })
    : page.evaluate(angles => window.dispatchEvent(new DeviceOrientationEvent("deviceorientation", angles)), { alpha, beta, gamma });
  // A turn as a hand makes it, from one side to the other, a step a frame.
  async function turn(from, to, steps = 30) {
    for (let n = 1; n <= steps; ++n) {
      await hold(...from.map((angle, axis) => (angle + (to[axis] - angle) * n / steps + 360 * (axis === 0)) % 360));
      await delay(16);
    }
    await delay(1500);
  }
  await page.waitForFunction(() => globalThis.__dolly?.gpu?.stats?.presents > 5, null, { timeout: 120_000, polling: 100 });
  await delay(12_000);
  const question = page.locator("#motion-question");
  assert.equal(await question.count(), 0, "a flat desktop asks nothing");
  await page.locator("#gpu-display").tap({ position: { x: 200, y: 700 } });
  await page.locator("#buttons button", { hasText: "space" }).tap();
  await question.waitFor();
  await delay(1500);
  await picture("1-asked");
  await question.locator("button", { hasText: "Allow" }).tap();
  // Leaning back a little, as one sits: that is straight ahead.
  await turn([0, 60, 0], [0, 60, 0.2], 10);
  const straight = await picture("2-straight");
  for (const [name, to] of [["3-left", [24, 60, 0]], ["4-right", [-24, 60, 0]], ["5-above", [0, 80, 0]], ["6-below", [0, 40, 0]]]) {
    await turn([0, 60, 0], to);
    assert.notDeepEqual(await picture(name), straight, `${name}: the room is seen from another side`);
    await turn(to, [0, 60, 0]);
  }
});
