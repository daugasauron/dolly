// DeckCraft on gpu@0, on a real adapter, in Chrome on the private X display DISPLAY names
// (docs/gpu.md). deckcraft-aurora opens DeckCraft's sample, Northern Lights, saved as PowerPoint, and
// draws it without WebGPU errors, in its dark theme. A paragraph is typed after the title slide's
// subtitle, Ctrl+S saves the presentation in place, and once Ctrl+Alt+W has closed the window the
// shell's deckcraft-cli finds the paragraph in the saved file's outline. The clipboard and Firefox
// are wordcraft-gpu-browser.mjs's, on the same platform.
// Usage: node demos/deckcraft/test/deckcraft-gpu-browser.mjs
import assert from "node:assert/strict";
import { shownColor, shownShades } from "../../../test/browser.mjs";
import { delay, demoTest, shellPrompt } from "../../browser.mjs";

const typed = "Typed on the page in Dolly.";
await demoTest("deckcraft-gpu", { image: "deckcraft-aurora", webgpu: "window" }, async ({ open }) => {
  const errors = [];
  const { page, run, prompt } = await open({ prompt: null, viewport: { width: 1600, height: 900 }, setup: page => {
    page.on("pageerror", error => errors.push(error.message));
    // WebGPU's validation errors reach the page's console after their batch is answered.
    page.on("console", message => { if (message.text().startsWith("Dolly GPU:")) errors.push(message.text()); });
  } });
  // The page shows its frames: the slide is white above the title slide's band, which is blue
  // to orange through purple, and the ribbon dark.
  const band = async () => { const [red, green, blue] = await shownColor(page, 600, 730); return blue > 180 && red < 140 && green < 140; };
  for (const end = Date.now() + 60_000; !await band(); await delay(250)) {
    assert.ok(Date.now() < end, `the slide's band is not blue at its left: ${await shownColor(page, 600, 730)}`);
  }
  assert.deepEqual((await shownColor(page, 1300, 250)).map(value => value > 240), [true, true, true], "the slide is white");
  const ribbon = await shownShades(page, { x: 0, y: 0, width: 1600, height: 160 });
  assert.ok(ribbon.dark > 0.5 && ribbon.light < 0.2, `the ribbon is dark: ${JSON.stringify(ribbon)}`);
  // A click on the subtitle edits its text, as in PowerPoint; Ctrl+End goes to its end. Keys go
  // 30 ms apart, as GridCraft's test types them.
  await page.mouse.click(918, 536);
  await delay(1000);
  await page.keyboard.press("Control+End");
  await delay(500);
  await page.keyboard.press("Enter");
  await page.keyboard.type(typed, { delay: 30 });
  await delay(1000);
  await page.keyboard.press("Control+s");
  await delay(5000);
  // The page has no window manager: Ctrl+Alt+W is the window's close button, as on the desktop.
  // Unsaved, DeckCraft would ask first.
  await page.keyboard.press("Control+Alt+w");
  await page.waitForFunction(() => !__dolly.gpu.active, null, { polling: 250 });
  await prompt(shellPrompt);
  await run("deckcraft-cli convert ~/Documents/aurora.pptx /tmp/aurora.txt");
  await run("grep -qxF 'Northern Lights' /tmp/aurora.txt");
  await run(`grep -qF '${typed}' /tmp/aurora.txt`);
  assert.deepEqual(errors, [], "no WebGPU or page errors");
});
