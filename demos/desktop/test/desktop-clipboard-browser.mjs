// Copy and paste on the desktop by keys alone, as a user's: no clipboard permission and no testing
// preference. GridCraft in an X window (x11-window's CLIPBOARD), Ghostty beside it, and a field of the page
// beside Dolly for the browser's clipboard, which x11-clipboard joins with X's. A range GridCraft copies
// pastes beside Dolly and within GridCraft; text copied beside Dolly and a word Ghostty copies paste into
// GridCraft. A paste is read back by copying it again. Values typed into GridCraft keep every key, typed at
// a person's pace on the page's keyboard. A key held in the page repeats in Ghostty as the browser repeats
// it. In Chrome alone, since only the X server is in it: a key held through XTest types once, and a value
// Pi's desktop tool types through xdotool keeps every key.
// Usage: [DOLLY_BROWSER=firefox] node demos/desktop/test/desktop-clipboard-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { copyBesideDolly, pasteBesideDolly } from "../../../test/browser.mjs";
import { accent, at, changed, click, desktop, ghostty, keep, near, sleep, type, until } from "./gpu-desktop.mjs";
import { commands as xdotoolCommands } from "../../pi/desktop/desktop.js";

const range = "$48,200\t$51,340\n$39,150\t$37,980\n";
// Where IceWM puts the windows: Ghostty, the first, at the left, a strip of it left of GridCraft's
// window, and GridCraft's sheet right of Ghostty.
const ghosttyStrip = [30, 400], appArea = [1200, 760];

for (const name of browsers) await desktop(name, async page => {
  // The app's copy, arrived in the browser's clipboard: what a paste beside Dolly gives.
  const copied = async chord => {
    await page.evaluate(() => { delete document.documentElement.dataset.clipboardCopy; });
    await page.keyboard.press(chord);
    await until(page, name, () => page.evaluate(() => document.documentElement.dataset.clipboardCopy === "copied"), 20,
      `${chord} did not reach the browser's clipboard`);
    return pasteBesideDolly(page);
  };
  // GridCraft's Go To (F5): a cell or a range selected.
  const select = async cell => {
    await page.keyboard.press("F5");
    await sleep(1500);
    await type(page, cell);
    await page.keyboard.press("Enter");
    await sleep(1000);
  };
  const pasteInto = async cell => {
    await select(cell);
    await page.keyboard.press("Control+v");
    await sleep(2000);
  };

  await ghostty(page, name);
  await keep(page);
  await type(page, "amy install gridcraft xdotool > /tmp/amy 2>&1; gridcraft --sample sales > /tmp/gridcraft 2>&1 &\n");
  await until(page, name, async () => (await changed(page)).pixels > 500_000, 300, "GridCraft's window");
  await sleep(5000);
  await click(page, appArea);
  await sleep(1000);

  // A value typed into a cell at a person's pace, a key held 60 ms and 100 ms between keys, read back
  // by copying it.
  await select("B44");
  for (const key of "-0.812") {
    await page.keyboard.press(key, { delay: 60 });
    await sleep(100);
  }
  await page.keyboard.press("Enter");
  await sleep(1000);
  await select("B44");
  assert.equal((await copied("Control+c")).trim(), "-0.812", "a value typed at a person's pace");

  // Held keys, in Ghostty's shell: it reads each as a line and fills a line of the terminal in one
  // colour if it has as many sixes as were pressed, in another if not (its echo above shows them).
  // The commands have only characters type() presses as a US keyboard's.
  const screen = [0, 0, 1600, 900], fill = colour => `printf '\\033[48;2;${colour.join(";")}m%320s\\033[0m\\n' ''`;
  const reads = (count, [right, wrong]) =>
    `read -r held; if [ "$held" = ${"6".repeat(count)} ]; then ${fill(right)}; else ${fill(wrong)}; fi`;
  // The verdict is the screenshot's that shows one colour or the other: Firefox's next screenshot,
  // loaded, may lack the display's frame (16 December: 42,560 pixels of the right colour, then
  // under 500, the shell's green line on the screen).
  const verdict = async ([right, wrong], failure) => {
    let shown;
    await until(page, name, async () => (shown = [await near(page, screen, right), await near(page, screen, wrong)]).some(count => count > 500), 60,
      `${failure}: the shell gave no verdict`);
    console.log(`${name}: ${failure}: ${shown[0]} pixels of the right colour, ${shown[1]} of the wrong`);
    assert.ok(shown[0] > 500, failure);
  };
  await click(page, ghosttyStrip);
  // The focused window's taskbar button has its title in the accent: Ghostty's is the first.
  await until(page, name, async () => await near(page, [520, 3, 312, 18], accent) > 50, 20, "Ghostty did not take the focus");
  // A key held 1.5 s through XTest: the X server repeats no key itself (its timer repeated
  // xdotool's 50 ms keys while GridCraft scrolled: 0.65 became 0.665, round 11p).
  const once = [[0, 255, 0], [255, 0, 0]], repeated = [[0, 0, 255], [255, 128, 0]], reading = [0, 255, 255];
  if (name === "chromium") {
    await type(page, `clear; xdotool keydown 6; sleep 1.5; xdotool keyup 6; xdotool key Return; ${reads(1, once)}\n`);
    await verdict(once, "a key held through XTest types once");
  }
  // A key held in the page once the shell reads (its cyan line): its press, then a repeat every
  // 33 ms, as a browser sends a held key.
  await type(page, `clear; ${fill(reading)}; ${reads(31, repeated)}\n`);
  await until(page, name, async () => await near(page, screen, reading) > 500, 30, "the shell did not read");
  await page.keyboard.down("6");
  for (let repeat = 0; repeat < 30; repeat++) {
    await sleep(33);
    await page.keyboard.down("6");
  }
  await page.keyboard.up("6");
  await page.keyboard.press("Enter");
  await verdict(repeated, "a key held in the page types its press and its 30 repeats");
  // A value typed by Pi's desktop tool's xdotool commands, run from Ghostty's shell as the tool runs them:
  // straight after Go To's Return, while GridCraft scrolls to the cell (at the tool's former 15 ms a key,
  // 0.65 became 65; at 100 ms a key too once, round 10 of 0.1.10).
  if (name === "chromium") {
    const asPi = actions => actions.flatMap(xdotoolCommands).map(args => `xdotool ${args.join(" ")}`).join("; ");
    await click(page, ghosttyStrip);
    await sleep(1000);
    await type(page, `clear; ${asPi([{ type: "click", x: appArea[0], y: appArea[1] }])}; sleep 1; ` +
      `${asPi([{ type: "key", keys: "ctrl+g" }])}; sleep 1.5; ${asPi([{ type: "type", text: "B60" }, { type: "key", keys: "Return" },
        { type: "type", text: "0.65" }, { type: "key", keys: "Return" }])}; printf '\\033[2J\\033[H\\033[48;2;255;0;255m%320s\\033[0m\\n' ''\n`);
    // The shell's last command fills Ghostty, whose strip shows left of GridCraft, with a colour: xdotool has typed.
    await until(page, name, async () => await near(page, [0, 0, 1600, 900], [255, 0, 255]) > 500, 120, "the commands of Pi's desktop tool did not end");
    await sleep(1000);
    await select("B60");
    assert.equal((await copied("Control+c")).trim(), "0.65", "a value typed as Pi's desktop tool types it");
  } else {
    await click(page, appArea);
    await sleep(1000);
  }

  await select("C5:D6");
  assert.equal(await copied("Control+c"), range, "GridCraft's copy beside Dolly");
  await pasteInto("B26");
  await copyBesideDolly(page, "7\t8\n9\t10\n");
  await pasteInto("B22");
  await select("B22:C23");
  assert.equal(await copied("Control+c"), "7\t8\n9\t10\n", "text copied beside Dolly pasted into GridCraft");
  await select("B26:C27");
  assert.equal(await copied("Control+c"), range, "GridCraft's copy pasted into GridCraft");

  // A word Ghostty copies (Ctrl+Insert) pastes into GridCraft.
  await click(page, ghosttyStrip);
  await sleep(1000);
  await type(page, "clear; echo 4242\n");
  await sleep(1500);
  await page.mouse.move(...await at(page, 31, 65));
  await sleep(400);
  for (const pause of [70, 90, 70, 0]) { await (pause === 90 || pause === 0 ? page.mouse.up() : page.mouse.down()); await sleep(pause); }
  await sleep(500);
  assert.equal(await copied("Control+Insert"), "4242", "Ghostty's copy beside Dolly");
  await click(page, appArea);
  await sleep(1000);
  await pasteInto("B30");
  await select("B30");
  assert.equal((await copied("Control+c")).trim(), "4242", "Ghostty's copy pasted into GridCraft");
  console.log(`desktop clipboard: ${name} passed`);
});
