// cyndi's window as its browser tests see it: where its controls are, its pixels, and keys and
// clicks as a hand makes them. The transcript is pixels, so a check is a figure a cell draws: a
// square, green when the check holds and blue when it does not, awaited where it was absent.
import { mkdir } from "node:fs/promises";
import { delay, framePoint, waitForDisplay } from "../../browser.mjs";

const evidence = new URL("../../../build/evidence/", import.meta.url).pathname;
export const green = [0, 255, 0], blue = [0, 0, 255], red = [255, 0, 0];
// Where the window's controls are, in its pixels (the toolbar's row, the editor's first line, past its numbers).
export const toolbar = 24, packagesButton = 983, filesButton = 1080, consoleButton = 1172, firstLine = 71, lineHeight = 22, code = 100;
// A point in the console, under the transcript.
export const inConsole = [950, 600];

// The box of the transcript's pixels (its right half) within 40 of colour: { count, left, top, right, bottom }.
function find(colour) {
  const { width, height } = displaySnapshot, data = displaySnapshot.getContext("2d").getImageData(0, 0, width, height).data;
  const box = { count: 0, left: width, top: height, right: 0, bottom: 0 };
  for (let y = 0; y < height; y++) {
    for (let x = width >> 1; x < width; x++) {
      const at = (y * width + x) * 4;
      if (Math.abs(data[at] - colour[0]) + Math.abs(data[at + 1] - colour[1]) + Math.abs(data[at + 2] - colour[2]) >= 40) continue;
      Object.assign(box, { count: box.count + 1, left: Math.min(box.left, x), top: Math.min(box.top, y),
        right: Math.max(box.right, x), bottom: Math.max(box.bottom, y) });
    }
  }
  return box;
}
export const seen = async (page, colour) => { await waitForDisplay(page, () => true); return page.evaluate(find, colour); };
// Awaits more pixels of colour than least: by default a square's, 100 by 100 less its ticks.
export async function shows(page, colour, what, { least = 8000, timeout = 180_000 } = {}) {
  for (const deadline = Date.now() + timeout; ;) {
    const box = await seen(page, colour);
    if (box.count > least) return box;
    if (Date.now() > deadline) {
      await mkdir(evidence, { recursive: true });
      const shot = `${evidence}cyndi-failed-${page.context().browser().browserType().name()}.png`;
      await page.screenshot({ path: shot });
      throw new Error(`cyndi never showed ${what} (${shot}, ${box.count} pixels)`);
    }
    await delay(500);
  }
}

// The file's PEP 723 block, as the cell reads it: the text between its first two "# ///".
export const block = 'open(__file__).read().split("# ///")[1]';
// A cell drawing the check's square: axes that fill a figure, which shows (one with no axes would not).
export const square = check => `import matplotlib.pyplot as plt
plt.figure(figsize=(1, 1)).add_axes((0, 0, 1, 1), facecolor="#00ff00" if ${check} else "#0000ff")`;

// A click as a hand makes it: ImGui takes a field's first click only after the pointer is over it.
export async function click(page, x, y) {
  await page.mouse.move(...await framePoint(page, x, y));
  await delay(200);
  await page.mouse.down();
  await delay(100);
  await page.mouse.up();
}
// pip install's arguments, typed into the packages panel, whose field has the keys as it opens.
export async function install(page, what) {
  await click(page, packagesButton, toolbar);
  await delay(500);
  await page.keyboard.type(what);
  await page.keyboard.press("Enter");
}
// A click and the keys after it in one burst: the keys go where the click sends them (cyndi
// routed them before ImGui took the click, to where they went before it).
export async function clickAndType(page, x, y, text) {
  const point = await framePoint(page, x, y);
  await page.mouse.move(...point);
  await page.mouse.down();
  await page.mouse.up();
  await page.keyboard.type(text);
}
// A control chord, which reaches the program by way of the runtime (it decides whether the chord
// is the terminal's interrupt key): keys typed at once after it may come first.
export async function chord(page, keys) {
  await page.keyboard.press(`Control+${keys}`);
  await delay(500);
}

// Code typed in bursts of twenty keys, each as fast as keys come (a key's press and release in one
// batch of events), the program idle between them: a longer burst overflows the page's input ring
// (256 records) before the program's next frame reads it, and the rest is dropped.
export async function type(page, text) {
  for (let start = 0; start < text.length; start += 20) {
    await page.keyboard.type(text.slice(start, start + 20));
    await delay(300);
  }
}

// Runs the cell under the cursor until it draws a green square: a package pip still installs
// fails its import.
export async function until(page, what) {
  for (let tries = 0; tries < 30; tries++) {
    await chord(page, "Enter");
    try { return await shows(page, green, what, { timeout: 10_000 }); } catch {}
  }
  throw new Error(`cyndi never showed ${what}`);
}
