// The forest from an empty profile: it grows by itself, a word is found in every line and lights up, Enter goes to a line that lies
// level, the band sets the day.
// Usage: node demos/forest/test/forest-browser.mjs, on the display DISPLAY names; pictures go to build/forest-*.png
import assert from "node:assert/strict";
import { delay, demoTest } from "../../browser.mjs";
import { handle } from "../play.mjs";

const browser = process.env.DOLLY_BROWSER ?? "chromium";
await demoTest("forest", { image: "forest", webgpu: "window", browser, timeout: 400_000, server: { handle } }, async ({ open }) => {
  const refused = [], began = Date.now(), { page } = await open({ prompt: null, path: "/play/", viewport: { width: 1600, height: 900 } });
  page.on("console", message => { if (/WGSL|Dolly GPU:|invalid|is not valid/i.test(message.text())) refused.push(message.text()); });
  const shot = async (name, waits = 0) => (await delay(waits), page.screenshot({ path: `build/forest-${name}.png` }));
  // The middle of a part's colours, and how much it changes from one point to the next.
  const part = (png, x, y, width, height) => page.evaluate(async ([data, x, y, width, height]) => {
    const bitmap = await createImageBitmap(new Blob([Uint8Array.from(atob(data), c => c.charCodeAt(0))])), canvas = new OffscreenCanvas(width, height), context = canvas.getContext("2d");
    context.drawImage(bitmap, -x, -y); const d = context.getImageData(0, 0, width, height).data, sum = [0, 0, 0]; let rough = 0; for (let i = 0; i < d.length; i += 4) { for (let k = 0; k < 3; k++) sum[k] += d[i + k]; if (i) rough += Math.abs(d[i + 1] - d[i - 3]); }
    const [red, green, blue] = sum.map(v => v / width / height); return { light: (red + green + blue) / 3, red, green, blue, rough: rough / width / height };
  }, [png.toString("base64"), x, y, width, height]);
  // Its own page has the first days at once, which grow, and the program's own picture goes on from there.
  while ((await shot("still")).length < 400_000) await delay(100); await page.waitForFunction(() => document.querySelector("#still video").currentTime > 0.3, null, { timeout: 0 }); await page.waitForFunction(() => document.getElementById("still").hidden, null, { timeout: 0 }); await shot("start");
  console.log(`a picture after ${Date.now() - began} ms`);
  const middle = [500, 300, 350, 290], early = await shot("early", 1000), whole = await shot("whole", 15_000); assert.notDeepEqual(early, whole);
  const day = await part(whole, ...middle); await page.keyboard.type("mutex"); const evening = await part(await shot("found", 1500), ...middle); assert.ok(evening.light < day.light * 0.85, `evening: ${day.light} to ${evening.light}`);
  await page.keyboard.press("Enter"); const line = await part(await shot("line", 3500), 300, 425, 600, 24); assert.ok(line.red > line.blue + 60 && line.rough > 4, `a line found, lit and lettered: ${JSON.stringify(line)}`);
  await page.keyboard.press("Escape"), await page.keyboard.press("Escape"), await delay(3500); const now = await part(await shot("again"), ...middle);
  await page.mouse.click(300, 855); const then = await part(await shot("september", 1500), ...middle); assert.ok(Math.abs(then.rough - now.rough) > 2, `another day: ${now.rough} to ${then.rough}`);
  assert.deepEqual(refused, []); await page.close();
  if (browser !== "chromium") return;  // Only Chrome's driver can hold and move a finger.
  // A finger: what it drags moves with it, and a tap on a trunk goes there.
  const viewport = { width: 390, height: 844 }, phone = (await open({ prompt: null, path: "/play/", viewport, device: { viewport, deviceScaleFactor: 3, isMobile: true, hasTouch: true } })).page, cdp = await phone.context().newCDPSession(phone);
  const finger = (type, x, y) => cdp.send("Input.dispatchTouchEvent", { type, touchPoints: type === "touchEnd" ? [] : [{ x, y, id: 1 }] }), look = async name => phone.screenshot({ path: `build/forest-${name}.png` });
  const differs = (one, other) => phone.evaluate(async pictures => { // of a strip in the middle of the clearing: how far apart its points are
    const [a, b] = await Promise.all(pictures.map(async data => { const bitmap = await createImageBitmap(new Blob([Uint8Array.from(atob(data), c => c.charCodeAt(0))])), canvas = new OffscreenCanvas(900, 300), context = canvas.getContext("2d"); context.drawImage(bitmap, -130, -1500); return context.getImageData(0, 0, 900, 300).data; }));
    let sum = 0; for (let i = 0; i < a.length; i++) sum += Math.abs(a[i] - b[i]); return sum / a.length;
  }, [one, other].map(png => png.toString("base64")));
  while ((await look("phone")).length < 1_000_000) await delay(100); await delay(14_000);
  const still = await look("phone"), rest = await differs(still, await look("phone-still"));
  await finger("touchStart", 200, 600); for (let i = 1; i <= 10; i++) await finger("touchMove", 200, 600 - 12 * i), await delay(16); await finger("touchEnd"); await delay(800);
  const dragged = await look("phone-dragged"), drag = await differs(still, dragged); assert.ok(drag > 8 && drag > 4 * rest, `dragged: ${rest} still, ${drag} after`);
  await finger("touchStart", 217, 380), await delay(50), await finger("touchEnd"), await delay(3000); const tap = await differs(dragged, await look("phone-tapped")); assert.ok(tap > 8 && tap > 4 * rest, `tapped: ${tap}`);
  // Find takes the page's focus in the tap, which is what opens a phone's keyboard; what is typed is looked for.
  const { x, y, width, height } = await phone.locator("#find").boundingBox(); assert.ok(width >= 44 && height >= 44, "Find is a fingertip wide");
  const before = await look("phone-find"); await finger("touchStart", x + width / 2, y + height / 2), await finger("touchEnd"); await phone.waitForFunction(() => document.activeElement?.id === "keyboard", null, { timeout: 5000 });
  await phone.keyboard.type("mutex"); await phone.keyboard.press("Enter"); await delay(4000); const found = await differs(before, await look("phone-found")); assert.ok(found > 8, `found: ${found}`);
});
