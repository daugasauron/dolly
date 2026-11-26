// Donna on x11-desktop: amy installs it in xterm's shell, and donna run default opens a GTK
// window that twm places at one click, with a nested Dolly session in it: wasmtime, interpreting
// inside Dolly, boots the default image from the page's image directory. Typed there,
// echo $((6*7)) prints the line that echo 42 prints, and date +%z the offset of the browser's zone
// (Asia/Kolkata here), which Donna hands its session as the page hands the outer one. Prints the
// time to the nested prompt.
// Usage: [DOLLY_BROWSER=firefox] node demos/donna/test/donna-browser.mjs
import assert from "node:assert/strict";
import { mkdir } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, framePoint, shellPrompt, snapshotDisplay } from "../../browser.mjs";

const evidence = new URL("../../../build/donna-evidence/", import.meta.url).pathname;
const at = (page, x, y) => framePoint(page, x + 0.5, y + 0.5);
// Types text as a person does on a US keyboard: X maps keys, not characters.
const shifted = { ">": "Period", "$": "Digit4", "(": "Digit9", ")": "Digit0", "&": "Digit7", "*": "Digit8", "?": "Slash",
  "+": "Equal", "%": "Digit5" };
async function type(page, text) {
  for (const character of text) {
    if (shifted[character]) await page.keyboard.press(`Shift+${shifted[character]}`);
    else if (/[A-Z]/.test(character)) await page.keyboard.press(`Shift+Key${character}`);
    else await page.keyboard.press(character === " " ? "Space" : character === "\n" ? "Enter" : character);
  }
}
// A box of the X server's frame: its lines of text, top to bottom, each a digest of its lit
// pixels with their places in the line. Lines are the runs of pixel rows that differ from the
// background, which is the colour of the box's first pixel.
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
// Until the box's lines stay as they are for `quiet` milliseconds, and `enough` holds of them.
async function settled(page, box, enough, what, timeout, quiet = 5000) {
  const started = performance.now();
  for (let before = "", since = started; ;) {
    const now = await lines(page, box), text = now.join();
    if (text !== before) [before, since] = [text, performance.now()];
    else if (performance.now() - since > quiet && enough(now)) return now;
    assert.ok(performance.now() - started < timeout, what);
    await delay(500);
  }
}

for (const browser of browsers) await demoTest("donna", { image: "x11-desktop", timeout: 1_800_000, browser }, async ({ open }) => {
  await mkdir(evidence, { recursive: true });
  // The browser's zone, which no machine's default is likely to be: India's, without daylight saving.
  const { page, run, prompt } = await open({ prompt: null, device: { viewport: { width: 1600, height: 1000 }, timezoneId: "Asia/Kolkata" } });
  page.setDefaultTimeout(0);
  await page.waitForFunction(() => __dolly.transport.graphicsActive() && document.querySelector("#display").width === 1600,
    null, { timeout: 120_000, polling: 100 });
  // xterm's window at +40+300, white once it draws.
  const xterm = [50, 330, 300, 100];
  await settled(page, xterm, () => true, "xterm draws", 120_000, 3000);
  await page.mouse.move(...await at(page, 200, 450));
  await delay(500);
  await type(page, "amy install donna > /tmp/amy 2>&1; echo $? >> /tmp/amy; donna run default > /tmp/donna 2>&1 &\n");
  const started = performance.now();
  // twm asks where the window goes: it names the window at the screen's corner and its outline
  // follows the pointer, here to the right of the terminal. One click places it.
  const corner = [620, 20];
  await page.mouse.move(...await at(page, ...corner));
  for (;;) {
    if ((await lines(page, [0, 0, 110, 24])).length) break;
    assert.ok(performance.now() - started < 600_000, "twm asks where Donna's window goes");
    await delay(1000);
  }
  console.log(`donna ${browser}: its window asked for a place ${((performance.now() - started) / 1000).toFixed(0)} s after the command`);
  await page.mouse.click(...await at(page, ...corner));
  const placed = performance.now();
  // The nested session's terminal, inside GTK's header bar and twm's frame: its last line is
  // the nested shell's prompt once the default image has started.
  const terminal = [640, 100, 900, 580];
  const booted = await settled(page, terminal, shown => shown.length > 1, "the nested session shows its prompt", 900_000);
  console.log(`donna ${browser}: the nested shell's prompt showed ${((performance.now() - placed) / 1000).toFixed(0)} s after the click`);
  await page.screenshot({ path: `${evidence}${browser}-prompt.png` });
  // Keys reach the window under the pointer, here beside the text read, and the nested shell computes.
  await page.mouse.move(...await at(page, 1570, 400));
  await delay(500);
  await type(page, "echo $((6*7))\n");
  await settled(page, terminal, shown => shown.length === booted.length + 2, "the nested shell answers", 300_000);
  await type(page, "echo 42\n");
  const shown = await settled(page, terminal, shown => shown.length === booted.length + 4, "the nested shell answers again", 300_000);
  await page.screenshot({ path: `${evidence}${browser}-answer.png` });
  const [arithmetic, answer, literal, same, nestedPrompt] = shown.slice(-5);
  assert.equal(answer, same, "echo $((6*7)) prints the line echo 42 prints");
  assert.equal(nestedPrompt, booted.at(-1), "the prompt is back");
  assert.equal(new Set([arithmetic, answer, literal, nestedPrompt]).size, 4, "four different lines");
  // The nested session's clock is in the browser's zone.
  await type(page, "date +%z\n");
  await settled(page, terminal, shown => shown.length === booted.length + 6, "the nested shell tells its zone", 300_000);
  await type(page, "echo +0530\n");
  const zoned = await settled(page, terminal, shown => shown.length === booted.length + 8, "the nested shell answers again", 300_000);
  await page.screenshot({ path: `${evidence}${browser}-zone.png` });
  const [, offset, , india] = zoned.slice(-5);
  assert.equal(offset, india, "date +%z prints the browser zone's offset, +0530");
  // The X server ends, Donna with it, and the terminal's shell reads what amy and Donna printed.
  await page.mouse.move(...await at(page, 200, 450));
  await delay(500);
  await type(page, "kill $(cat /tmp/.X0-pid)\n");
  await prompt(shellPrompt);
  await run("grep -q 'donna installed' /tmp/amy && tail -n 1 /tmp/amy | grep -qx 0");
  await run("! grep -q -e panicked -e 'Fontconfig error' /tmp/donna");
});
