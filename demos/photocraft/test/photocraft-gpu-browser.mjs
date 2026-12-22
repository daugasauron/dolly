// PhotoCraft on gpu@0, on a real adapter, in Chrome on the private X display DISPLAY names
// (docs/gpu.md). photocraft-photos opens the Great Wave and draws it without WebGPU errors; Ctrl+I
// inverts it. Ctrl+O is the page's picker (upload@0): a picture of the test's own opens, Ctrl+S saves
// it through zenity, whose dialog takes the page and gives it back, and the page offers the file it
// wrote (download@0), whose bytes the browser's download holds. The clipboard and Firefox are
// wordcraft-gpu-browser.mjs's, on the same platform.
// Usage: node demos/photocraft/test/photocraft-gpu-browser.mjs
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { crc32, deflateSync } from "node:zlib";
import { shownColor, shownShades } from "../../../test/browser.mjs";
import { delay, demoTest } from "../../browser.mjs";

// A PNG of one colour, WIDTH by HEIGHT.
function png(width, height, rgb) {
  const chunk = (type, data) => {
    const head = Buffer.alloc(8), tail = Buffer.alloc(4);
    head.writeUInt32BE(data.length);
    head.write(type, 4, "latin1");
    tail.writeUInt32BE(crc32(Buffer.concat([head.subarray(4), data])));
    return Buffer.concat([head, data, tail]);
  };
  const header = Buffer.alloc(13);
  header.writeUInt32BE(width);
  header.writeUInt32BE(height, 4);
  header[8] = 8; // bits per channel
  header[9] = 2; // RGB
  const row = Buffer.concat([Buffer.from([0]), Buffer.alloc(width * 3, Buffer.from(rgb))]);
  return Buffer.concat([Buffer.from("\x89PNG\r\n\x1a\n", "latin1"), chunk("IHDR", header),
    chunk("IDAT", deflateSync(Buffer.concat(Array(height).fill(row)))), chunk("IEND", Buffer.alloc(0))]);
}

await demoTest("photocraft-gpu", { image: "photocraft-photos", webgpu: "window" }, async ({ open }) => {
  const errors = [];
  const { page } = await open({ prompt: null, viewport: { width: 1600, height: 900 }, setup: page => {
    page.on("pageerror", error => errors.push(error.message));
    // WebGPU's validation errors reach the page's console after their batch is answered.
    page.on("console", message => { if (message.text().startsWith("Dolly GPU:")) errors.push(message.text()); });
  } });
  const until = async (shown, what) => {
    for (const end = Date.now() + 90_000; !await shown(); await delay(250)) {
      if (Date.now() < end) continue;
      await page.screenshot({ path: "build/photocraft-failed.png" });
      throw new Error(`PhotoCraft never showed ${what} (build/photocraft-failed.png)`);
    }
  };
  // The canvas about its middle, white until the picture is decoded and uploaded; the print's paper
  // is light (0.59 of it, 0 dark), and dark once inverted (0.67, 0 light; 22 December).
  const canvas = () => shownShades(page, { x: 250, y: 250, width: 800, height: 400 });
  await until(async () => { const { light } = await canvas(); return light > 0.3 && light < 0.9; }, "the Great Wave");
  const { dark, light } = await canvas();
  await page.mouse.click(800, 450);
  await page.keyboard.press("Control+i");
  await until(async () => { const now = await canvas(); return now.dark > 0.4 && now.dark < 0.9 && now.light < 0.15; }, "the Great Wave inverted");
  console.log(`photocraft-gpu: the photo ${JSON.stringify({ dark, light })}, inverted ${JSON.stringify(await canvas())}`);
  // The browser keeps the picked file's name, so the document is named for its bytes; its Save
  // As is PhotoCraft's PSD in zenity's dialog, and the page offers what it wrote.
  await page.keyboard.press("Control+o");
  await page.setInputFiles("#file-upload[open] input", { name: "orange.png", mimeType: "image/png", buffer: png(640, 400, [240, 140, 20]) });
  await until(async () => { const [red, green, blue] = await shownColor(page, 650, 480); return red > 200 && green > 100 && green < 180 && blue < 60; },
    "the picture uploaded");
  await page.keyboard.press("Control+s");
  // Enter takes the dialog's name, once the dialog is up; before, PhotoCraft does nothing with it.
  const offer = page.locator("#downloads button", { hasText: "Save upload.psd" });
  await until(async () => { await page.keyboard.press("Enter"); await delay(3000); return offer.isVisible(); }, "the file saved");
  const download = page.waitForEvent("download");
  await offer.click();
  const psd = await readFile(await (await download).path());
  assert.equal(psd.toString("latin1", 0, 4), "8BPS", "the download is the PSD PhotoCraft wrote");
  assert.deepEqual([psd.readUInt32BE(18), psd.readUInt32BE(14)], [640, 400], "of the picture uploaded");
  assert.deepEqual(errors, [], "no WebGPU or page errors");
});
