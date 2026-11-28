// Mousepad alone on the page (GDK_BACKEND=dolly, in the default image, which has
// no X server; desktop-category-apps-browser.mjs opens it on the desktop's X server): its
// window fills the page, a click puts the caret at the end of the file's line,
// the keyboard types, a menu opens at a press over what was drawn and leaves
// those pixels as they were when Escape closes it, as a dialog does, Ctrl+C
// copies to the browser's clipboard and Ctrl+V pastes from it, Ctrl+S saves
// and Ctrl+Q gives the terminal back. The shell reads the file.
// Usage: [DOLLY_BROWSER=firefox] node demos/gtk-apps/test/gtk-standalone-browser.mjs
import { mkdir } from "node:fs/promises";
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, framePoint, shellPrompt, snapshotDisplay } from "../../browser.mjs";

const evidence = new URL("../../../build/gtk-apps-evidence/", import.meta.url).pathname;
const at = (page, x, y) => framePoint(page, x + 0.5, y + 0.5);
// A digest of the frame's pixels in a box, and how many are lighter than the page behind the windows.
const region = async (page, [x, y, w, h]) => { await snapshotDisplay(page); return page.evaluate(([x, y, w, h]) => {
  const data = displaySnapshot.getContext("2d").getImageData(x, y, w, h).data;
  let lit = 0, digest = 0;
  for (let i = 0; i < data.length; i += 4) {
    if (data[i] + data[i + 1] + data[i + 2] > 96) lit++;
    digest = (digest * 31 + data[i] + 7 * data[i + 1] + 13 * data[i + 2]) >>> 0;
  }
  return { lit, digest };
}, [x, y, w, h]); };
async function until(page, condition, tries, failure) {
  for (let tried = 0; !await condition(); tried++) {
    if (tried > tries) {
      await page.screenshot({ path: `${evidence}standalone-failed.png` });
      throw new Error(failure);
    }
    await delay(250);
  }
}
const frameSize = page => page.evaluate(() => { const { width, height } = document.querySelector("#display"); return [width, height]; });
// What is drawn in the box when it has been the same for half a second.
async function settled(page, box) {
  let last = await region(page, box);
  for (let tried = 0; tried < 120; tried++) {
    await delay(500);
    const now = await region(page, box);
    if (now.digest === last.digest) return now;
    last = now;
  }
  throw new Error("the display never came to rest");
}
// X maps keys, not characters: a shifted character is Shift and its key.
// The keys of " 42", then Ctrl+S; Mousepad has saved when the file holds the line.
async function writesAndSaves(page, box) {
  const before = (await region(page, box)).digest;
  for (const key of ["Space", "4", "2"]) await page.keyboard.press(key);
  await until(page, async () => (await region(page, box)).digest !== before, 120, "Mousepad showed nothing typed");
  await page.keyboard.press("Control+KeyS");
  await delay(2000);
}

for (const browser of browsers) {
  await mkdir(evidence, { recursive: true });
  // Firefox's testing pref lets the page read the clipboard at a paste without a prompt.
  const launch = browser === "firefox" ? { "dom.events.testing.asyncClipboard": true } : undefined;
  await demoTest("gtk-standalone alone", { image: "default", timeout: 600_000, browser, launch }, async ({ open }) => {
    const { page, run, start, prompt } = await open({ viewport: { width: 1280, height: 800 } });
    await run("amy install mousepad > /tmp/amy.log 2>&1 && mkdir /tmp/files && echo dolly > /tmp/files/note.txt");
    const running = start("GDK_BACKEND=dolly mousepad /tmp/files/note.txt > /tmp/mousepad.log 2>&1");
    await page.waitForFunction(() => __dolly.transport.graphicsActive(), null, { timeout: 120_000, polling: 100 });
    const [width, height] = await frameSize(page);
    // Its window is the whole frame: along each edge no pixel of the page behind the windows is left.
    await settled(page, [0, 0, width, height]);
    await page.screenshot({ path: `${evidence}standalone-${browser}-start.png` });
    for (const edge of [[0, 0, width, 1], [0, height - 1, width, 1], [0, 0, 1, height], [width - 1, 0, 1, height]]) {
      assert.equal((await region(page, edge)).lit, edge[2] * edge[3], "Mousepad's window does not fill the page");
    }
    // The file's one line is below the menu bar; a click right of it puts the caret at its end.
    const line = [0, 28, 400, 20], below = [20, 80, 280, 300], top = [width / 2 - 150, 0, 300, 40];
    await page.mouse.click(...await at(page, 300, 37));
    await delay(500);
    await writesAndSaves(page, line);
    // A menu is a window of its own over the text view, and a dialog another: each leaves the pixels under it as they were.
    const text = (await settled(page, below)).digest, bar = (await region(page, top)).digest;
    await page.mouse.click(...await at(page, 22, 12));
    await until(page, async () => (await region(page, below)).digest !== text, 120, "no menu at a press on File");
    await page.screenshot({ path: `${evidence}standalone-${browser}-menu.png` });
    await page.keyboard.press("Escape");
    await until(page, async () => (await region(page, below)).digest === text, 120, "the menu left its pixels behind");
    await page.keyboard.press("Control+KeyO");
    await until(page, async () => (await region(page, top)).digest !== bar, 240, "no dialog at Ctrl+O");
    await settled(page, top);
    await page.screenshot({ path: `${evidence}standalone-${browser}-dialog.png` });
    await page.keyboard.press("Escape");
    await until(page, async () => (await region(page, top)).digest === bar, 120, "the dialog left its pixels behind");
    // The text, copied, is the browser's clipboard; what the browser's clipboard has, a paste brings in.
    await page.evaluate(() => { delete document.documentElement.dataset.clipboardCopy; });
    await page.keyboard.press("Control+KeyA");
    await page.keyboard.press("Control+KeyC");
    await page.waitForFunction(() => document.documentElement.dataset.clipboardCopy === "copied");
    assert.equal((await page.evaluate(() => navigator.clipboard.readText())).trim(), "dolly 42");
    await page.evaluate(() => navigator.clipboard.writeText("\npasted"));
    await page.keyboard.press("Control+End");
    const second = [0, 45, 400, 20], empty = (await region(page, second)).digest;
    await page.keyboard.press("Control+KeyV");
    await until(page, async () => (await region(page, second)).digest !== empty, 120, "nothing pasted");
    await page.keyboard.press("Control+KeyS");
    await delay(2000);
    await page.keyboard.press("Control+KeyQ");
    assert.equal(await running.done, 0, "Mousepad did not end at Ctrl+Q");
    await prompt(shellPrompt);
    await run("grep -qx 'dolly 42' /tmp/files/note.txt && grep -qx pasted /tmp/files/note.txt");
  });
}
