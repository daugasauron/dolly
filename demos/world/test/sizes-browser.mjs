// Usage: [SHOTS=DIRECTORY] [OPENS=640x400] node demos/world/test/sizes-browser.mjs
// The world's screen made another size again and again, with lands changing meanwhile: does the program live?
import { delay, demoTest } from "../../browser.mjs";
const opens = (process.env.OPENS ?? "1600x900").split("x").map(Number);
await demoTest("sizes", { image: "world", webgpu: "window", browser: "chromium", timeout: 270_000 }, async ({ open }) => {
  const { page, text } = await open({ prompt: null, viewport: { width: opens[0], height: opens[1] } });
  let refused = null, turns = 0;
  page.on("console", message => { if (!/No GPU commands|Dolly GPU/.test(message.text())) return;
    // The first says why; what follows only names what the first left broken.
    if (!refused) refused = message.text().slice(0, 200);
    console.log(`after ${turns} sizes: ${message.text().slice(0, 400)}`); });
  const presents = () => page.evaluate(() => globalThis.__dolly?.gpu?.stats?.presents ?? 0);
  await page.waitForFunction(() => globalThis.__dolly?.gpu?.stats?.presents > 5, null, { timeout: 90_000 });
  await delay(2500);
  if (process.env.SHOTS) await page.screenshot({ path: `${process.env.SHOTS}/world-opened-${opens[0]}.png` });
  const from = Date.now();
  for (; Date.now() - from < (process.env.OPENS ? 25_000 : 100_000) && !refused; turns++) {
    const width = 1100 + (turns * 173) % 820, height = 640 + (turns * 97) % 440;
    await page.setViewportSize({ width, height });
    await delay(350);
    if (turns % 6 === 5) await page.mouse.click([126, 198, 274, 338, 405, 65][(turns / 6 | 0) % 6], height - 37);
  }
  // As small as a window somebody drags: seen, not only alive.
  for (const [width, height] of [[1098, 650], [640, 400]]) {
    await page.setViewportSize({ width, height }); await delay(2500);
    if (process.env.SHOTS) await page.screenshot({ path: `${process.env.SHOTS}/world-size-${width}.png` });
  }
  const a = await presents(); await delay(1500);
  const draws = await presents() > a;
  console.log(`${turns} sizes in ${((Date.now() - from) / 1000).toFixed(0)} s; refused: ${refused}; draws still: ${draws}`);
  if (refused || !draws) throw new Error("the program ended: " + (await text()).slice(-400));
});
