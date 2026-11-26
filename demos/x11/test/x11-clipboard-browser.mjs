// The browser's clipboard and X's in x11-desktop, whose session starts x11-clipboard: amy installs
// Mousepad from xterm's shell, the browser's text is pasted into it with Ctrl+V and saved, and its
// text, selected and copied there, is the browser's. The terminal's shell then reads the file.
// Usage: [DOLLY_BROWSER=firefox] node demos/x11/test/x11-clipboard-browser.mjs
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, framePoint, shellPrompt, snapshotDisplay } from "../../browser.mjs";

// A digest of the frame's pixels in a box, and how many are not the root window's black.
const region = async (page, [x, y, w, h]) => { await snapshotDisplay(page); return page.evaluate(([x, y, w, h]) => {
  const data = displaySnapshot.getContext("2d").getImageData(x, y, w, h).data;
  let lit = 0, digest = 0;
  for (let i = 0; i < data.length; i += 4) {
    if (data[i] + data[i + 1] + data[i + 2] > 0) lit++;
    digest = (digest * 31 + data[i] + 7 * data[i + 1] + 13 * data[i + 2]) >>> 0;
  }
  return { lit, digest };
}, [x, y, w, h]); };
async function until(condition, tries, failure) {
  for (let tried = 0; !await condition(); tried++) {
    if (tried > tries) throw new Error(await failure());
    await delay(500);
  }
}
const at = (page, x, y) => framePoint(page, x + 0.5, y + 0.5);
// X maps keys, not characters: a shifted character is Shift and its key.
const shifted = { ">": "Period", "$": "Digit4", "(": "Digit9", ")": "Digit0", "&": "Digit7" };
async function type(page, text) {
  for (const character of text) {
    if (shifted[character]) await page.keyboard.press(`Shift+${shifted[character]}`);
    else if (/[A-Z]/.test(character)) await page.keyboard.press(`Shift+Key${character}`);
    else await page.keyboard.press(character === " " ? "Space" : character === "\n" ? "Enter" : character);
  }
}
// Where twm puts Mousepad's window at a click (gtk-apps-browser.mjs's editor), a box of its text,
// and its first line.
const place = [860, 30], inside = [870, 60, 400, 320], line = [870, 88];
const pasted = "pasted from the browser";

for (const browser of browsers) await demoTest("x11 clipboard", { image: "x11-desktop", timeout: 900_000, browser,
  launch: browser === "firefox" ? { "dom.events.testing.asyncClipboard": true } : undefined }, async ({ open }) => {
  const { page, run, prompt } = await open({ prompt: null });
  await page.waitForFunction(() => globalThis.__dolly?.transport.graphicsActive() && document.querySelector("#display").width === 1600,
    null, { timeout: 120_000, polling: 100 });
  // xterm's window, which the session places at +40+300, shows Slop's prompt.
  await until(async () => (await region(page, [42, 320, 484, 316])).lit > 100, 240, () => "no prompt in xterm");
  await page.mouse.move(...await at(page, 300, 625));
  await delay(300);
  // twm names a new window at the screen's corner until a click places it.
  const corner = [0, 0, 70, 22], unplaced = (await region(page, corner)).digest;
  // Slop puts one program in the background, not a list: amy installs first.
  await type(page, "printf '' > /tmp/paste.txt; amy install mousepad > /tmp/amy 2>&1\n");
  await type(page, "mousepad /tmp/paste.txt &\n");
  await until(async () => (await region(page, corner)).digest !== unplaced, 600, () => "twm never asked where Mousepad's window goes");
  await page.mouse.move(...await at(page, ...place));
  await delay(300);
  await page.mouse.click(...await at(page, ...place));
  let last;
  await until(async () => {
    const before = last;
    last = await region(page, inside);
    await delay(500);
    return last.lit > inside[2] * inside[3] / 2 && last.digest === before?.digest;
  }, 240, () => "Mousepad drew no window");
  await page.mouse.click(...await at(page, ...line));
  await delay(500);

  // The browser's text, pasted with Ctrl+V: x11-clipboard answers Mousepad's request for CLIPBOARD.
  await page.evaluate(text => navigator.clipboard.writeText(text), pasted);
  await page.keyboard.press("Control+v");
  await delay(1000);
  // And Mousepad's text, selected and copied there, is the browser's: the pasted text, once it has
  // arrived (the browser's clipboard holds another text until then).
  await page.evaluate(() => navigator.clipboard.writeText("something else"));
  await until(async () => {
    await page.keyboard.press("Control+a");
    await page.keyboard.press("Control+c");
    await delay(500);
    return await page.evaluate(() => navigator.clipboard.readText()) === pasted;
  }, 60, async () => `the browser's clipboard holds ${await page.evaluate(() => navigator.clipboard.readText())} after a copy in Mousepad`);
  await page.keyboard.press("Control+s");
  await delay(2000);

  // The X server ends, and the terminal's shell reads the saved file.
  await page.mouse.move(...await at(page, 300, 625));
  await delay(300);
  await type(page, "kill $(cat /tmp/.X0-pid)\n");
  await prompt(shellPrompt);
  await run(`grep -qx '${pasted}' /tmp/paste.txt`);
});
