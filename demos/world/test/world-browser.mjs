// The world on gpu@0 with a real adapter: it is seen within seconds, keys and a held finger fly, a changed line is compiled in the tab and
// the land becomes the new one, a mistake is shown at its line and the old land stays.
// Usage: [SHOTS=DIRECTORY] [DOLLY_BROWSER=firefox] [WIDTH=1600 HEIGHT=900 | PHONE=1] node demos/world/test/world-browser.mjs
import { browsers } from "../../browsers.mjs";
import { delay, demoTest } from "../../browser.mjs";
import { phone as hand } from "../../../test/browser.mjs";

const [browser] = browsers, shots = process.env.SHOTS, phone = process.env.PHONE === "1";
const size = phone ? { width: 390, height: 844 } : { width: Number(process.env.WIDTH ?? 1600), height: Number(process.env.HEIGHT ?? 900) };
await demoTest("world", { image: "world", webgpu: "window", timeout: 280_000, browser }, async ({ open }) => {
  const began = Date.now(), since = () => `${((Date.now() - began) / 1000).toFixed(2)} s`;
  const { page, waitText } = await open({ prompt: null, ...phone ? { device: { viewport: size, deviceScaleFactor: 3, hasTouch: true, ...browser === "chromium" && { isMobile: true } } } : { viewport: size } });
  page.on("console", message => console.log(`page: ${message.text().slice(0, 300)}`));
  // What it says on leaving: a land that was given up looks like any other in a picture nobody reads.
  const leave = async () => { await page.keyboard.press("Control+c"); const said = (await waitText(/a side it drew/)).match(/world: (\d+) lands fell[^\n]*/); console.log(said[0]); if (said[1] !== "0") throw new Error("a land was given up"); };
  let n = 10;
  const shot = async what => { if (shots) await page.screenshot({ path: `${shots}/world-${phone ? "phone" : "pc"}-${++n}-${what}.png` }); console.log(`${what}: ${since()}`); };
  const touch = phone && await hand(browser, page), press = point => phone ? touch.tap(point) : page.mouse.click(...point);
  await page.waitForFunction(() => globalThis.__dolly?.gpu?.stats?.presents > 0, null, { timeout: 120_000, polling: 20 });
  console.log(`the first picture: ${since()}`);
  // The code over a sky and a sea; then the card draws, and the land rises out of the sea.
  await shot("opening");
  await page.waitForFunction(() => globalThis.__dolly?.gpu?.stats?.presents > 8, null, { timeout: 120_000, polling: 20 });
  console.log(`the card draws: ${since()}`);
  await delay(1500); await shot("rises"); await delay(4500); await shot("first");
  if (phone) {
    let last;
    const finger = (type, ...point) => touch.fingers(type, [last = point.length ? point : last]);
    await finger("touchStart", 108, 393); for (let x = 108; x > 20; x -= 4) { await finger("touchMove", x, 393); await delay(30); } await delay(700); await shot("sun-low"); await finger("touchEnd"); await delay(300);
    await finger("touchStart", 250, 600); await delay(3000); await shot("finger-flies"); await finger("touchEnd"); await delay(300);
    for (const [name, at] of Object.entries(JSON.parse(process.env.BUTTONS ?? "{}"))) { await press(at); await delay(1200); await shot(`${name}-1`); await delay(3500); await shot(`${name}-2`); }
    if (process.env.BUTTONS) {
      // The first line's `size`, drawn by a finger.
      await press([25, 780]); await delay(4000);
      await finger("touchStart", 190, 135); for (let x = 190; x < 250; x += 4) { await finger("touchMove", x, 135); await delay(30); } await delay(400); await shot("while-drawn"); await finger("touchEnd");
      await press([348, 780]); await delay(6000); await shot("flies-alone");
    }
    await leave(); return;
  }
  // The sun drawn down: no compiler, no new heights.
  await page.mouse.move(164, 456); await page.mouse.down(); await page.mouse.move(60, 456, { steps: 20 }); await delay(700); await shot("sun-low"); await page.mouse.move(163, 456, { steps: 20 }); await page.mouse.up(); await delay(700); await shot("sun-back");
  await page.keyboard.down("w"); await page.keyboard.down("d"); await delay(1500); await page.keyboard.up("d"); await delay(1500); await page.keyboard.up("w"); await shot("flown");
  for (const [name, x] of [["dunes", 126], ["islands", 198], ["crater", 274], ["city", 338], ["bursts", 405]]) {
    await press([x, 863]); await delay(1000); await shot(`${name}-1`); await delay(500); await shot(`${name}-2`); await delay(2500); await shot(`${name}-3`);
  }
  await press([65, 863]); await delay(4000); await shot("alps-again");
  // The number of `size` drawn sideways, then a mistake in the last line.
  await press([465, 863]); await delay(6000); await shot("flies-alone"); await press([465, 863]);
  await page.mouse.move(299, 142); await page.mouse.down(); await page.mouse.move(350, 142, { steps: 20 }); await delay(400); await shot("while-drawn"); await page.mouse.move(270, 142, { steps: 20 }); await page.mouse.up(); await delay(3000); await shot("number-drawn");
  await press([200, 526]); await page.keyboard.press("End"); await page.keyboard.type(" oops"); await delay(3000); await shot("mistake");
  // Another shape of the text: that is compiled here.
  for (let k = 0; k < 6; k++) await page.keyboard.press("Backspace");
  await page.keyboard.type(" + 0.2 * sinf(x * 9);"); await delay(14_000); await shot("line-changed"); await page.keyboard.press("Escape");
  // Past a line's end writes at its end; what one types first raises the whole land, and the eye with it.
  await press([65, 863]); await delay(5000); await press([300, 285]); await delay(400); await shot("past-the-end");
  await press([74, 237]); await page.keyboard.type("high += 0.1; "); await delay(2000); await shot("compiles"); await delay(14_000); await shot("land-raised"); await page.keyboard.press("Escape"); await leave();
});
