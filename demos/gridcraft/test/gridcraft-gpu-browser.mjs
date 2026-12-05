// GridCraft on gpu@0, on a real adapter, on the private X display DISPLAY names: Chrome on Vulkan,
// or the installed Firefox (docs/gpu.md). gridcraft-sales opens its Quarterly Sales Dashboard and
// draws it without WebGPU errors, in its dark theme from the first frames. A quarter typed into a
// cell changes the total its row's formula computes, and a formula typed into an empty cell
// computes; Ctrl+S saves the workbook in place, and once its window's close button has quit it the
// shell's gridcraft-cli reads the values from it and finds every value stored there the one its
// formula computes.
// Copy and paste are the page's clipboard (clipboard@0), by keys alone, as a user's: a range
// copied pastes into a field of the page beside Dolly and into other cells, and text copied in that
// field pastes into cells, each pair of which a formula then sums.
// Usage: [DOLLY_BROWSER=firefox] node demos/gridcraft/test/gridcraft-gpu-browser.mjs
import assert from "node:assert/strict";
import { chromium } from "playwright-core";
import { copyBesideDolly, launchInstalledFirefox, pasteBesideDolly, shownColor, shownShades } from "../../../test/browser.mjs";
import { startBrowserServer } from "../../../test/browser-server.mjs";
import { browsers } from "../../browsers.mjs";

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));

for (const name of browsers) {
  assert.ok(["chromium", "firefox"].includes(name));
  const server = await startBrowserServer(new URL("../../..", import.meta.url).pathname, "gridcraft-sales");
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
    await page.goto(server.origin + "/gridcraft-sales/");
    await page.waitForFunction(() => window.__dolly?.gpu?.active, null, { polling: 250, timeout: 180_000 });
    await page.waitForFunction(() => __dolly.gpu.stats?.frames > 0, null, { polling: 250, timeout: 180_000 });
    const shown = (Date.now() - started) / 1000;
    // Its first frames are the dark theme's, as the system's appearance is Dolly's: the ribbon
    // dark, not light, and the sheet's empty cells white.
    await sleep(500);
    const ribbon = await shownShades(page, { x: 0, y: 0, width: 1600, height: 160 });
    const cells = await shownShades(page, { x: 1100, y: 600, width: 400, height: 200 });
    assert.ok(ribbon.dark > 0.5 && ribbon.light < 0.2, `the ribbon is dark: ${JSON.stringify(ribbon)}`);
    assert.ok(cells.light > 0.6, `the empty cells are white: ${JSON.stringify(cells)}`);
    await sleep(5000);
    // The page shows its frames: an empty cell of the sheet is white, Sales' header dark blue.
    assert.deepEqual((await shownColor(page, 1200, 650)).map(value => value > 240), [true, true, true], "an empty cell is white");
    const [red, green, blue] = await shownColor(page, 120, 286);
    assert.ok(blue > 80 && red < 60 && green < 100, `the table's header is dark blue, not ${[red, green, blue]}`);
    // North's first quarter, 48,200, becomes 50,000: its total, =SUM(C5:F5), was 217,420. Go To
    // (F5) takes a cell's name; typing replaces its value and Enter keeps it. The click is on an
    // empty part of the sheet, which gives the window the keys; egui takes a frame's events
    // together, so F5 waits for a frame of its own, and keys go 30 ms apart: GridCraft starts a
    // cell's edit with the first character of a frame and drops the frame's other keys.
    const select = async cell => {
      await page.keyboard.press("F5");
      await sleep(1500);
      await page.keyboard.type(cell, { delay: 30 });
      await page.keyboard.press("Enter");
      await sleep(1000);
    };
    const enter = async (cell, text) => {
      await select(cell);
      await page.keyboard.type(text, { delay: 30 });
      await page.keyboard.press("Enter");
      await sleep(1000);
    };
    await page.mouse.click(1200, 650);
    await sleep(1000);
    await enter("C5", "50000");
    await enter("B19", "=G5*2");
    await select("C5:D6");
    await page.evaluate(() => { delete document.documentElement.dataset.clipboardCopy; });
    await page.keyboard.press("Control+c");
    await page.waitForFunction(() => document.documentElement.dataset.clipboardCopy === "copied", null, { timeout: 10_000 });
    assert.equal(await pasteBesideDolly(page), "$50,000\t$51,340\n$39,150\t$37,980\n");
    await select("B26");
    await page.keyboard.press("Control+v");
    await sleep(2000);
    await enter("B28", "=SUM(B26:C27)");
    await copyBesideDolly(page, "7\t8\n9\t10\n");
    await select("B22");
    await page.keyboard.press("Control+v");
    await sleep(2000);
    await enter("B24", "=SUM(B22:C23)");
    await sleep(2000);
    await page.screenshot({ path: `build/gridcraft-sales-${name}.png` });
    const frames = await page.evaluate(() => __dolly.gpu.stats.frames);
    await page.keyboard.press("Control+s");
    await sleep(5000);
    // Its own title bar's close button: Ctrl+Q is Quick Analysis, as in Excel.
    await page.mouse.click(1577, 18);
    await page.waitForFunction(() => !__dolly.gpu.active, null, { polling: 250, timeout: 60_000 });
    await page.evaluate(() => __dolly.waitForInteractiveTerminal(/dolly:[^\n]*\$\s*$/, "shell"));
    const run = async command => assert.equal(await page.evaluate(text => __dolly.submit(text), command), 0, command);
    await run("test \"$(gridcraft-cli eval '=G5' --in ~/Documents/sales.xlsx)\" = 219220");
    await run("test \"$(gridcraft-cli eval '=B19' --in ~/Documents/sales.xlsx)\" = 438440");
    await run("test \"$(gridcraft-cli eval '=B24' --in ~/Documents/sales.xlsx)\" = 34");
    await run("test \"$(gridcraft-cli eval '=B28' --in ~/Documents/sales.xlsx)\" = 178470");
    // The values GridCraft stored are those its formulas compute.
    await run("gridcraft-cli check ~/Documents/sales.xlsx");
    assert.deepEqual(errors, [], `${name}: no WebGPU or page errors`);
    console.log(`gridcraft-gpu: ${name} passed (shown in ${shown.toFixed(1)} s, ${frames} frames; ` +
      `the first ribbon ${Math.round(ribbon.dark * 100)}% dark)`);
  } finally {
    clearTimeout(deadline);
    await browser.close();
    await server.close();
  }
}
