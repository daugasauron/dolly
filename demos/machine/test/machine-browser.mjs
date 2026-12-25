// The machine left alone, at the sizes the front page's window gives it on a PC and on a phone, and at
// others: once it is there the first offered command and the terminal are inside the picture; so
// they are after a drag across the room, a hand's or the one by which the page reads the terminal's
// text (page/terminal-text.mjs: on 25 December 2026 the front page's window did so in a slow start,
// and threw the view away); and a press on the command is taken. A failure prints what the page sent.
// Usage, on a screen with a graphics card: node demos/machine/test/machine-browser.mjs [WIDTHxHEIGHT...]
import assert from "node:assert/strict";
import { demoTest, delay } from "../../browser.mjs";
import { phone } from "../../../test/browser.mjs";

const browser = process.env.DOLLY_BROWSER ?? "chromium";
const handheld = { deviceScaleFactor: 3, hasTouch: true, ...browser === "chromium" && { isMobile: true } };  // Firefox has no isMobile.
const sizes = process.argv.length > 2 ? process.argv.slice(2) : ["1036x648", "1280x800", "390x800", "844x390"];

// In CSS pixels: the box around the picture's yellow of the first offered command, how many there are,
// and the share of the picture that is the terminal's black.
async function seen(page) {
  const png = (await page.screenshot({ scale: "css" })).toString("base64");
  return page.evaluate(async png => {
    const image = await createImageBitmap(new Blob([Uint8Array.from(atob(png), letter => letter.charCodeAt(0))]));
    // Firefox gives the picture in the screen's own pixels whatever `scale` says.
    const { innerWidth: width, innerHeight: height } = globalThis, context = new OffscreenCanvas(width, height).getContext("2d");
    context.drawImage(image, 0, 0, width, height);
    const { data } = context.getImageData(0, 0, width, height), box = { left: width, top: height, right: 0, bottom: 0 };
    let yellow = 0, black = 0;
    for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
      const [red, green, blue] = data.subarray((y * width + x) * 4);
      if (red + green + blue < 6) black++;
      if (Math.abs(red - 0xf2) > 4 || Math.abs(green - 0xc3) > 4 || Math.abs(blue - 0x4f) > 4) continue;
      yellow++;
      box.left = Math.min(box.left, x), box.right = Math.max(box.right, x);
      box.top = Math.min(box.top, y), box.bottom = Math.max(box.bottom, y);
    }
    return { ...box, yellow, terminal: black / (width * height), width, height };
  }, png);
}

for (const size of sizes) await demoTest(`machine ${size}`, { image: "machine", webgpu: "window", browser, timeout: 400_000 }, async ({ open }) => {
  const [width, height] = size.split("x").map(Number), small = Math.min(width, height) < 500;
  const { page } = await open({ prompt: null, ...small ? { device: { viewport: { width, height }, ...handheld } } : { viewport: { width, height } } });
  await page.waitForFunction(() => __dolly.transport.graphicsActive() && __dolly.gpu?.stats?.frames > 0, null, { timeout: 90_000 });
  await page.evaluate(() => {
    const { inputTransport } = __dolly, push = inputTransport.pushPointer;
    globalThis.sent = [];
    inputTransport.pushPointer = (x, y, action, event) => {
      sent.push(`${Math.round(performance.now())} ms: action ${action} at ${Math.round(x)}, ${Math.round(y)}, button ${event?.button} ${event?.type ?? new Error().stack.split("\n")[2]?.trim()}`);
      return push.call(inputTransport, x, y, action, event);
    };
  });
  const there = async when => {
    const now = await seen(page);
    assert.ok(now.yellow > 1000 && now.terminal > 0.08,
      `${when}: ${JSON.stringify(now)}; the pointer:\n${await page.evaluate(() => sent.slice(-60).join("\n"))}`);
    return now;
  };
  while ((await seen(page)).yellow <= 1000) await delay(1000);
  await delay(5000);
  await there("5 s after the first offered command");
  await page.mouse.move(width * 0.6, height * 0.3);
  await page.mouse.down();
  await page.mouse.move(width * 0.3, height * 0.75, { steps: 8 });
  await page.mouse.up();
  await delay(3000);
  await there("after a drag");
  await page.evaluate(() => __dolly.visibleTerminalText().catch(() => {}));  // Nothing to read: a program has the display.
  await delay(3000);
  const { left, top } = await there("after the page read the terminal");
  if (small) await (await phone(browser, page)).tap([left + 12, top + 6]);
  else await page.mouse.click(left + 12, top + 6);
  await delay(2500);
  const { yellow } = await seen(page);
  assert.ok(yellow < 1000, `the command is still offered after a press: ${yellow}; the pointer:\n${await page.evaluate(() => sent.slice(-10).join("\n"))}`);
});
