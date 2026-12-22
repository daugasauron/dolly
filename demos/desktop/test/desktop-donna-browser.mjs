// Donna on the desktop, from Ghostty. donna run wine opens Donna's window, in which Wine's desktop shows, and
// a click on its Start button opens its Start menu (the owner, 2026-11-28: its clicks did nothing). Then
// donna run: Donna's first screen, whose first choice, the command line, Enter takes: a nested Dolly
// session, where echo $((6*7)) prints the line that echo 42 prints. In Chrome: Donna's window is X's.
// It needs the donna package in the site's index (a 9 GB image build).
// Usage: node demos/desktop/test/desktop-donna-browser.mjs
import assert from "node:assert/strict";
import { mkdir } from "node:fs/promises";
import { demoTest, snapshotDisplay } from "../../browser.mjs";
import { accent, click, evidence, focusedFrame, ghostty, near, openDesktop, sleep, type, until } from "./gpu-desktop.mjs";

const name = "chromium";
// A box's lines of text, top to bottom, each a digest of its lit pixels.
const lines = async (page, box) => { await snapshotDisplay(page); return page.evaluate(([x, y, width, height]) => {
  const data = displaySnapshot.getContext("2d").getImageData(x, y, width, height).data;
  const lit = (column, row) => [0, 1, 2].some(channel => data[(row * width + column) * 4 + channel] !== data[channel]);
  const found = [];
  let digest = 0, top = -1;
  for (let row = 0; row <= height; row++) {
    let any = false;
    for (let column = 0; row < height && column < width; column++) {
      if (!lit(column, row)) continue;
      if (top < 0) top = row;
      any = true;
      digest = (digest * 31 + column * 4099 + (row - top) * 7 + data[(row * width + column) * 4]) >>> 0;
    }
    if (!any && top >= 0) { found.push(digest); digest = 0; top = -1; }
  }
  return found;
}, box); };
// The lines once there are ENOUGH of them and they have stayed the same for five seconds.
async function settled(page, box, enough, seconds, failure) {
  let shown = [], since = performance.now();
  await until(page, name, async () => {
    const now = await lines(page, box);
    if (now.join() !== shown.join()) [shown, since] = [now, performance.now()];
    return enough(now) && performance.now() - since > 5000;
  }, seconds, failure);
  return shown;
}

await demoTest("desktop donna", { image: "desktop", timeout: 900_000 }, async ({ open }) => {
  await mkdir(evidence, { recursive: true });
  const { page } = await openDesktop(open, name);
  await ghostty(page, name);
  // Donna's window, which opens at the right of Ghostty's: its frame once it has the focus.
  const donna = async command => {
    let frame = null;
    await type(page, `${command}\n`);
    await until(page, name, async () => (frame = await focusedFrame(page)) !== null && frame[0] > 100, 300, `${command} opened no window`);
    return frame;
  };
  // Wine's desktop fills the window, its taskbar along the bottom, Start at its left end.
  const [left, top, right, bottom] = await donna("amy install donna > /tmp/amy 2>&1; donna run wine > /tmp/wine.log 2>&1 &");
  await until(page, name, async () => await near(page, [(left + right) >> 1, (top + bottom) >> 1, 100, 100], [58, 110, 165], 3) === 10_000, 300,
    "Wine's desktop did not show in Donna's window");
  await page.screenshot({ path: `${evidence}donna-wine.png` });
  await click(page, [left + 46, bottom - 18]);
  await until(page, name, async () => await near(page, [left + 122, bottom - 180, 8, 30], [212, 208, 200], 3) === 240, 60,
    "Wine's Start menu did not open at a click");
  await page.keyboard.press("Control+Alt+w");
  await until(page, name, async () => (await focusedFrame(page))?.[0] !== left, 60, "Ctrl+Alt+W did not close Donna's window");

  // Ghostty's strip left of Donna's window, then the first screen: its heading and first choice in the accent.
  await click(page, [150, 500]);
  await sleep(1000);
  const frame = await donna("donna run > /tmp/donna.log 2>&1 &");
  const terminal = [frame[0] + 8, frame[1] + 30, frame[2] - frame[0] - 16, frame[3] - frame[1] - 38];
  await until(page, name, async () => await near(page, terminal, accent) > 500, 300, "Donna's first screen never came");
  await page.keyboard.press("Enter");
  const booted = await settled(page, terminal, shown => shown.length > 0, 600, "Donna's nested session showed no prompt");
  await page.screenshot({ path: `${evidence}donna-prompt.png` });
  await type(page, "echo $((6*7))\n");
  await settled(page, terminal, shown => shown.length === booted.length + 2, 120, "the nested shell did not answer");
  await type(page, "echo 42\n");
  const [arithmetic, answer, literal, same] =
    (await settled(page, terminal, shown => shown.length === booted.length + 4, 120, "the nested shell did not answer again")).slice(-5);
  assert.equal(answer, same, "echo $((6*7)) prints the line echo 42 prints");
  assert.equal(new Set([arithmetic, answer, literal]).size, 3, "three different lines");
});
