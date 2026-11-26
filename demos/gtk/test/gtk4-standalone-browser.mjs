// gtk4-check, GTK 4 and libadwaita, from one package both ways, chosen at its
// start. Alone on the page (GDK_BACKEND=dolly, in the default image, which has
// no X server): its window fills the page, its view takes a click, keys and
// the wheel, its menu opens over what was drawn and a press outside it leaves
// those pixels as they were, as its alert dialog's Cancel does, its location
// entry takes keys and copies to and pastes from the browser's clipboard, its
// menu makes it fullscreen and back, and its Quit gives the terminal back. As
// a window on the X server (GDK_BACKEND=x11, in x11-desktop, where twm places
// it at a click): its view takes the same click and keys. The program writes
// each thing it is told; the shell reads that. The test sends no key a browser
// takes before the page (Escape, F11, Ctrl+T, Ctrl+Q), as a user cannot.
// Usage: [DOLLY_BROWSER=firefox] node demos/gtk/test/gtk4-standalone-browser.mjs
import { mkdir } from "node:fs/promises";
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, framePoint, shellPrompt, shellQuote, snapshotDisplay } from "../../browser.mjs";

const evidence = new URL("../../../build/gtk-evidence/", import.meta.url).pathname;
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
      await page.screenshot({ path: `${evidence}gtk4-failed.png` });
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
const changes = async (page, box, act, failure, tries = 120) => {
  const before = (await settled(page, box)).digest;
  await act();
  await until(page, async () => (await region(page, box)).digest !== before, tries, failure);
  return before;
};
const returns = (page, box, digest, failure) => until(page, async () => (await region(page, box)).digest === digest, 120, failure);
// X maps keys, not characters: a shifted character is Shift and its key.
const shifted = { ">": "Period", "$": "Digit4", "(": "Digit9", ")": "Digit0", "&": "Digit7", "_": "Minus" };
async function type(page, text) {
  for (const character of text) {
    if (shifted[character]) await page.keyboard.press(`Shift+${shifted[character]}`);
    else if (/[A-Z]/.test(character)) await page.keyboard.press(`Shift+Key${character}`);
    else await page.keyboard.press(character === " " ? "Space" : character === "\n" ? "Enter" : character);
  }
}
// The shell checks that the lines the program wrote, in order, begin so.
const wrote = expected => `awk -v want=${shellQuote(expected.join("|"))} ` +
  `'BEGIN { n = split(want, w, "|"); i = 1 } i <= n && index($0, w[i]) == 1 { i++ } END { exit i <= n }' /tmp/check.log`;

for (const browser of browsers) {
  await mkdir(evidence, { recursive: true });
  // Firefox's testing pref lets the page read the clipboard at a paste without a prompt.
  const launch = browser === "firefox" ? { "dom.events.testing.asyncClipboard": true } : undefined;
  await demoTest("gtk4-standalone alone", { image: "default", timeout: 600_000, browser, launch }, async ({ open }) => {
    const { page, run, start, prompt } = await open({ viewport: { width: 1280, height: 800 } });
    await run("amy install gtk4-check > /tmp/amy.log 2>&1");
    const running = start("GDK_BACKEND=dolly gtk4-check > /tmp/check.log 2>&1");
    await page.waitForFunction(() => __dolly.transport.graphicsActive(), null, { timeout: 120_000, polling: 100 });
    const [width, height] = await frameSize(page);
    // Its window is the whole frame: along each edge no pixel of the page behind the windows is left.
    await settled(page, [0, 0, width, height]);
    await page.screenshot({ path: `${evidence}gtk4-${browser}-start.png` });
    for (const edge of [[0, 0, width, 1], [0, height - 1, width, 1], [0, 0, 1, height], [width - 1, 0, 1, height]]) {
      assert.equal((await region(page, edge)).lit, edge[2] * edge[3], "gtk4-check's window does not fill the page");
    }
    // The view: a click marks it where it was, keys along its top, the wheel at its right.
    const view = [0, 140, width, height - 140], menuButton = [width - 137, 22], under = [width - 220, 50, 160, 220];
    // The menu's items, from the top: New Tab, Show a Dialog, Open a File, Choose a Colour, Fullscreen, Quit.
    const item = index => [width - 170, 73 + index * 32];
    await changes(page, view, async () => page.mouse.click(...await at(page, width / 2, 500)), "the view showed no click");
    await changes(page, view, () => page.keyboard.press("KeyA"), "the view showed no key");
    await page.keyboard.press("KeyB");
    await changes(page, view, () => page.mouse.wheel(0, 100), "the view showed no wheel");
    // The menu is a popup over the view and the banner; a press outside it closes it and leaves their pixels as they were.
    const shown = await changes(page, under, async () => page.mouse.click(...await at(page, ...menuButton)), "no menu at a click");
    await page.screenshot({ path: `${evidence}gtk4-${browser}-menu.png` });
    await page.mouse.click(...await at(page, 200, height - 100));
    await returns(page, under, shown, "the menu left its pixels behind");
    // Its second item shows an alert dialog in the window.
    const middle = [width / 2 - 100, height / 2 - 40, 200, 80];
    await page.mouse.click(...await at(page, ...menuButton));
    await settled(page, under);
    const before = await changes(page, middle, async () => page.mouse.click(...await at(page, ...item(1))), "no dialog from the menu");
    await settled(page, middle);
    await page.screenshot({ path: `${evidence}gtk4-${browser}-dialog.png` });
    await page.mouse.click(...await at(page, width / 2 - 74, height / 2 + 40));
    await returns(page, middle, before, "the dialog left its pixels behind");
    // The location entry: keys, Enter, and the browser's clipboard both ways.
    await page.mouse.click(...await at(page, width / 2, 22));
    for (const key of ["KeyD", "KeyO", "KeyL", "KeyL", "KeyY"]) await page.keyboard.press(key);
    await page.keyboard.press("Enter");
    await delay(500);
    await page.evaluate(() => { delete document.documentElement.dataset.clipboardCopy; });
    await page.keyboard.press("Control+KeyA");
    await page.keyboard.press("Control+KeyC");
    await page.waitForFunction(() => document.documentElement.dataset.clipboardCopy === "copied");
    assert.equal(await page.evaluate(() => navigator.clipboard.readText()), "dolly");
    await page.evaluate(() => navigator.clipboard.writeText("pasted"));
    await page.keyboard.press("Control+KeyA");
    await page.keyboard.press("Control+KeyV");
    await delay(500);
    await page.keyboard.press("Enter");
    await delay(500);
    // Fullscreen by the menu, and back: the program writes each.
    for (let twice = 0; twice < 2; twice++) {
      await changes(page, under, async () => page.mouse.click(...await at(page, ...menuButton)), "no menu at a click");
      await settled(page, under);
      await page.mouse.click(...await at(page, ...item(4)));
      await settled(page, [0, 0, width, height]);
    }
    await page.mouse.click(...await at(page, ...menuButton));
    await settled(page, under);
    await page.mouse.click(...await at(page, ...item(5)));
    assert.equal(await running.done, 0, "gtk4-check did not end at its Quit");
    await prompt(shellPrompt);
    await run(wrote(["mapped GdkDollyDisplay", "press 1", "key a", "key b", "scroll",
      "dialog shown", "dialog cancel", "entry dolly", "entry pasted", "fullscreen 1", "fullscreen 0", "quit"]));
  });

  await demoTest("gtk4-standalone on X", { image: "x11-desktop", timeout: 600_000, browser }, async ({ open }) => {
    const { page, run, prompt } = await open({ prompt: null });
    await page.waitForFunction(() => __dolly.transport.graphicsActive() && document.querySelector("#display").width === 1600,
      null, { timeout: 120_000, polling: 100 });
    // xterm's window, which the session places at +40+300, shows Slop's prompt; the pointer in it gives it the keys.
    await until(page, async () => (await region(page, [42, 320, 484, 316])).lit > 100, 480, "no prompt in xterm");
    await page.mouse.move(...await at(page, 300, 625));
    await delay(300);
    // twm names a new window at the screen's corner until a click places it.
    const corner = [0, 0, 70, 22], unplaced = (await region(page, corner)).digest, place = [560, 30];
    const view = [570, 195, 900, 500];
    await type(page, "amy install gtk4-check > /tmp/amy.log 2>&1; GDK_BACKEND=x11 gtk4-check > /tmp/check.log 2>&1 &\n");
    await until(page, async () => (await region(page, corner)).digest !== unplaced, 960, "twm never asked where gtk4-check's window goes");
    await page.mouse.move(...await at(page, ...place));
    await delay(300);
    await page.mouse.click(...await at(page, ...place));
    await until(page, async () => (await region(page, view)).lit > view[2] * view[3] / 2, 480, "gtk4-check drew no window");
    await settled(page, view);
    await changes(page, view, async () => page.mouse.click(...await at(page, 1000, 500)), "the view showed no click", 480);
    await changes(page, view, () => page.keyboard.press("KeyA"), "the view showed no key", 480);
    await page.screenshot({ path: `${evidence}gtk4-${browser}-x11.png` });
    // The shell ends the server, and with it the program, and reads its lines in the terminal that is back.
    await page.mouse.move(...await at(page, 300, 625));
    await delay(300);
    await type(page, "kill $(cat /tmp/.X0-pid)\n");
    await prompt(shellPrompt);
    await run(wrote(["mapped GdkX11Display", "press 1", "key a"]));
  });
}
