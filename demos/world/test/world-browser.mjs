// The world on gpu@0 with a real adapter: it is seen within seconds, keys and a held finger fly, a changed line is compiled in the tab and
// the land becomes the new one, a mistake is shown at its line and the old land stays.
// Usage: [SHOTS=DIRECTORY] [WIDTH=1600 HEIGHT=900 | PHONE=1] node demos/world/test/world-browser.mjs
import { delay, demoTest } from "../../browser.mjs";

const shots = process.env.SHOTS, phone = process.env.PHONE === "1";
const size = phone ? { width: 390, height: 844 } : { width: Number(process.env.WIDTH ?? 1600), height: Number(process.env.HEIGHT ?? 900) };
await demoTest("world", { image: "world", webgpu: "window", timeout: 280_000 }, async ({ open }) => {
  const began = Date.now(), since = () => `${((Date.now() - began) / 1000).toFixed(2)} s`;
  const { page } = await open({ prompt: null, ...phone ? { device: { viewport: size, deviceScaleFactor: 3, hasTouch: true, isMobile: true } } : { viewport: size } });
  page.on("console", message => console.log(`page: ${message.text().slice(0, 300)}`));
  let n = 10;
  const shot = async what => { if (shots) await page.screenshot({ path: `${shots}/world-${phone ? "phone" : "pc"}-${++n}-${what}.png` }); console.log(`${what}: ${since()}`); };
  const press = async ([x, y]) => phone ? page.touchscreen.tap(x, y) : page.mouse.click(x, y);
  await page.waitForFunction(() => globalThis.__dolly?.gpu?.stats?.presents > 0, null, { timeout: 120_000, polling: 20 });
  console.log(`the first picture: ${since()}`);
  await delay(2500); await shot("first");
  if (phone) {
    const cdp = await page.context().newCDPSession(page), finger = (type, x, y) => cdp.send("Input.dispatchTouchEvent", { type, touchPoints: type === "touchEnd" ? [] : [{ x, y, id: 1 }] });
    await finger("touchStart", 250, 560); await delay(3000); await shot("finger-flies"); await finger("touchEnd"); await delay(300);
    for (const [name, at] of Object.entries(JSON.parse(process.env.BUTTONS ?? "{}"))) { await press(at); await delay(1200); await shot(`${name}-1`); await delay(3500); await shot(`${name}-2`); }
    if (process.env.BUTTONS) {
      // The first line's `size`, drawn by a finger.
      await press([25, 780]); await delay(4000);
      await finger("touchStart", 190, 135); for (let x = 190; x < 250; x += 4) { await finger("touchMove", x, 135); await delay(30); } await delay(400); await shot("while-drawn"); await finger("touchEnd");
      await press([348, 780]); await delay(6000); await shot("flies-alone");
    }
    return;
  }
  await page.keyboard.down("w"); await page.keyboard.down("d"); await delay(1500); await page.keyboard.up("d"); await delay(1500); await page.keyboard.up("w"); await shot("flown");
  for (const [name, x] of [["dunes", 126], ["islands", 198], ["crater", 274], ["city", 338], ["bursts", 405]]) {
    await press([x, 863]); await delay(1000); await shot(`${name}-1`); await delay(500); await shot(`${name}-2`); await delay(2500); await shot(`${name}-3`);
  }
  await press([65, 863]); await delay(4000); await shot("alps-again");
  // The number of `size` drawn sideways, then a mistake in the last line.
  await press([465, 863]); await delay(6000); await shot("flies-alone"); await press([465, 863]);
  await page.mouse.move(299, 142); await page.mouse.down(); await page.mouse.move(350, 142, { steps: 20 }); await delay(400); await shot("while-drawn"); await page.mouse.move(270, 142, { steps: 20 }); await page.mouse.up(); await delay(3000); await shot("number-drawn");
  await press([200, 526]); await page.keyboard.press("End"); await page.keyboard.type(" oops"); await delay(3000); await shot("mistake");
});
