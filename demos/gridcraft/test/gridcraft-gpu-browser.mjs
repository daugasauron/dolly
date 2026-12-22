// GridCraft on gpu@0, on a real adapter, in Chrome on the private X display DISPLAY names
// (docs/gpu.md). gridcraft-sales opens its Quarterly Sales Dashboard and draws it without WebGPU
// errors, in its dark theme. A quarter typed into a cell changes the total its row's formula
// computes, and a formula typed into an empty cell computes; Ctrl+S saves the workbook in place, and
// once its window's close button has quit it the shell's gridcraft-cli reads the values from it and
// finds every value stored there the one its formula computes. The clipboard and Firefox are
// wordcraft-gpu-browser.mjs's, on the same platform.
// Usage: node demos/gridcraft/test/gridcraft-gpu-browser.mjs
import assert from "node:assert/strict";
import { shownColor, shownShades } from "../../../test/browser.mjs";
import { delay, demoTest, shellPrompt } from "../../browser.mjs";

await demoTest("gridcraft-gpu", { image: "gridcraft-sales", webgpu: "window" }, async ({ open }) => {
  const errors = [];
  const { page, run, prompt } = await open({ prompt: null, viewport: { width: 1600, height: 900 }, setup: page => {
    page.on("pageerror", error => errors.push(error.message));
    // WebGPU's validation errors reach the page's console after their batch is answered.
    page.on("console", message => { if (message.text().startsWith("Dolly GPU:")) errors.push(message.text()); });
  } });
  // The page shows its frames: the table's header is dark blue, an empty cell white, the ribbon dark.
  const header = async () => { const [red, green, blue] = await shownColor(page, 120, 286); return blue > 80 && red < 60 && green < 100; };
  for (const end = Date.now() + 60_000; !await header(); await delay(250)) {
    assert.ok(Date.now() < end, `the table's header is not dark blue: ${await shownColor(page, 120, 286)}`);
  }
  assert.deepEqual((await shownColor(page, 1200, 650)).map(value => value > 240), [true, true, true], "an empty cell is white");
  const ribbon = await shownShades(page, { x: 0, y: 0, width: 1600, height: 160 });
  assert.ok(ribbon.dark > 0.5 && ribbon.light < 0.2, `the ribbon is dark: ${JSON.stringify(ribbon)}`);
  // Go To (F5) takes a cell's name; typing replaces its value and Enter keeps it. The click is on an
  // empty part of the sheet, which gives the window the keys; egui takes a frame's events
  // together, so F5 waits for a frame of its own, and keys go 30 ms apart: GridCraft starts a
  // cell's edit with the first character of a frame and drops the frame's other keys.
  const enter = async (cell, text) => {
    await page.keyboard.press("F5");
    await delay(1500);
    await page.keyboard.type(cell, { delay: 30 });
    await page.keyboard.press("Enter");
    await delay(1000);
    await page.keyboard.type(text, { delay: 30 });
    await page.keyboard.press("Enter");
    await delay(1000);
  };
  await page.mouse.click(1200, 650);
  await delay(1000);
  // North's first quarter, 48,200, becomes 50,000: its total, =SUM(C5:F5), was 217,420.
  await enter("C5", "50000");
  await enter("B19", "=G5*2");
  await page.keyboard.press("Control+s");
  await delay(5000);
  // Its own title bar's close button: Ctrl+Q is Quick Analysis, as in Excel.
  await page.mouse.click(1577, 18);
  await page.waitForFunction(() => !__dolly.gpu.active, null, { polling: 250 });
  await prompt(shellPrompt);
  await run("test \"$(gridcraft-cli eval '=G5' --in ~/Documents/sales.xlsx)\" = 219220");
  await run("test \"$(gridcraft-cli eval '=B19' --in ~/Documents/sales.xlsx)\" = 438440");
  // The values GridCraft stored are those its formulas compute.
  await run("gridcraft-cli check ~/Documents/sales.xlsx");
  assert.deepEqual(errors, [], "no WebGPU or page errors");
});
