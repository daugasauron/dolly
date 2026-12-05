// WordCraft on gpu@0, on a real adapter, on the private X display DISPLAY names: Chrome on Vulkan,
// or the installed Firefox (docs/gpu.md). wordcraft-handbook opens WordCraft's sample, The Open
// Studio Handbook, and draws it without WebGPU errors, in its dark theme from the first frames. A
// paragraph typed at its end is copied, by keys alone as a user copies: it pastes into a field of
// the page beside Dolly and as the next paragraph; text copied in that field pastes as the one
// after, AltGr+W types | after it, Ctrl+S saves the document in place, and once Ctrl+Alt+W has
// closed the window the shell's
// wordcraft-cli reads the paragraphs from the saved file.
// Usage: [DOLLY_BROWSER=firefox] node demos/wordcraft/test/wordcraft-gpu-browser.mjs
import assert from "node:assert/strict";
import { chromium } from "playwright-core";
import { copyBesideDolly, launchInstalledFirefox, pasteBesideDolly, shownColor, shownShades } from "../../../test/browser.mjs";
import { startBrowserServer } from "../../../test/browser-server.mjs";
import { browsers } from "../../browsers.mjs";

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const typed = "Typed on the page in Dolly.", pasted = "Pasted from the browser.";

for (const name of browsers) {
  assert.ok(["chromium", "firefox"].includes(name));
  const server = await startBrowserServer(new URL("../../..", import.meta.url).pathname, "wordcraft-handbook");
  // Firefox hands WebGPU's frames to its compositor without reading them back, which a display
  // without a GPU, as Xvfb is, does not show: read back, its screenshots have them too.
  const browser = name === "firefox"
    ? await launchInstalledFirefox({ "dom.webgpu.allow-present-without-readback": false })
    : await chromium.launch({ channel: "chrome", headless: false,
      args: ["--no-sandbox", "--ozone-platform=x11", "--enable-unsafe-webgpu", "--use-angle=vulkan", "--enable-features=Vulkan,VulkanFromANGLE"] });
  const deadline = setTimeout(() => void browser.close(), 600_000);
  try {
    const context = await browser.newContext({ viewport: { width: 1600, height: 900 } });
    const page = await context.newPage(), errors = [];
    page.setDefaultTimeout(0);
    page.on("pageerror", error => errors.push(error.message));
    // WebGPU's validation errors reach the page's console after their batch is answered.
    page.on("console", message => { if (message.text().startsWith("Dolly GPU:")) errors.push(message.text()); });
    const started = Date.now();
    await page.goto(server.origin + "/wordcraft-handbook/");
    await page.waitForFunction(() => window.__dolly?.gpu?.active, null, { polling: 250, timeout: 180_000 });
    await page.waitForFunction(() => __dolly.gpu.stats?.frames > 0, null, { polling: 250, timeout: 180_000 });
    const shown = (Date.now() - started) / 1000;
    // Its first frames are the dark theme's, as the system's appearance is Dolly's: the ribbon
    // dark, not light, and the document's page, in its left margin, white.
    await sleep(500);
    const ribbon = await shownShades(page, { x: 0, y: 0, width: 1600, height: 160 });
    const margin = await shownShades(page, { x: 400, y: 620, width: 80, height: 220 });
    assert.ok(ribbon.dark > 0.5 && ribbon.light < 0.2, `the ribbon is dark: ${JSON.stringify(ribbon)}`);
    assert.ok(margin.light > 0.9, `the page is white: ${JSON.stringify(margin)}`);
    await sleep(5000);
    // WordCraft offers the sample's missing fonts (Aptos) for download; Escape closes the offer.
    await page.keyboard.press("Escape");
    await sleep(1000);
    // A click on the page's text gives the document the keys; Ctrl+End goes to its end. Keys go
    // 30 ms apart, as GridCraft's test types them.
    await page.mouse.click(700, 500);
    await sleep(1000);
    await page.keyboard.press("Control+End");
    await sleep(1000);
    await page.keyboard.press("Enter");
    await page.keyboard.type(typed, { delay: 30 });
    await sleep(1000);
    // The paragraph, selected and copied, pastes beside Dolly and as the next paragraph.
    await page.keyboard.press("Shift+Home");
    await sleep(1000);
    await page.evaluate(() => { delete document.documentElement.dataset.clipboardCopy; });
    await page.keyboard.press("Control+c");
    await page.waitForFunction(() => document.documentElement.dataset.clipboardCopy === "copied", null, { timeout: 10_000 });
    assert.equal(await pasteBesideDolly(page), typed);
    await page.keyboard.press("End");
    await page.keyboard.press("Enter");
    await page.keyboard.press("Control+v");
    await sleep(1000);
    // Text copied beside Dolly pastes as the paragraph after.
    await copyBesideDolly(page, pasted);
    await page.keyboard.press("End");
    await page.keyboard.press("Enter");
    await page.keyboard.press("Control+v");
    await sleep(2000);
    // AltGr+W types | on a Czech layout; browsers on Windows add Ctrl and Alt to AltGr, which
    // the page leaves out, so the window stays open.
    await page.evaluate(() => {
      for (const type of ["keydown", "keyup"]) document.body.dispatchEvent(new KeyboardEvent(type,
        { key: "|", code: "KeyW", ctrlKey: true, altKey: true, modifierAltGraph: true, bubbles: true }));
    });
    await sleep(1000);
    assert.ok(await page.evaluate(() => __dolly.gpu.active), "AltGr+W leaves the window open");
    await page.screenshot({ path: `build/wordcraft-handbook-${name}.png` });
    // The page shows its frames: the document's page, in its left margin, is white.
    assert.deepEqual((await shownColor(page, 430, 700)).map(value => value > 240), [true, true, true], "the page is white");
    const frames = await page.evaluate(() => __dolly.gpu.stats.frames);
    await page.keyboard.press("Control+s");
    await sleep(5000);
    // The page has no window manager: Ctrl+Alt+W is the window's close button, as on the desktop.
    await page.keyboard.press("Control+Alt+w");
    await page.waitForFunction(() => !__dolly.gpu.active, null, { polling: 250, timeout: 60_000 });
    await page.evaluate(() => __dolly.waitForInteractiveTerminal(/dolly:[^\n]*\$\s*$/, "shell"));
    const run = async command => assert.equal(await page.evaluate(text => __dolly.submit(text), command), 0, command);
    await run("wordcraft-cli text ~/Documents/handbook.docx > /tmp/handbook.txt");
    await run("grep -qxF 'The Open Studio Handbook' /tmp/handbook.txt");
    await run(`test "$(grep -cxF '${typed}' /tmp/handbook.txt)" = 2`);
    await run(`grep -qxF '${pasted}|' /tmp/handbook.txt`);
    assert.deepEqual(errors, [], `${name}: no WebGPU or page errors`);
    console.log(`wordcraft-gpu: ${name} passed (shown in ${shown.toFixed(1)} s, ${frames} frames; ` +
      `the first ribbon ${Math.round(ribbon.dark * 100)}% dark)`);
  } finally {
    clearTimeout(deadline);
    await browser.close();
    await server.close();
  }
}
