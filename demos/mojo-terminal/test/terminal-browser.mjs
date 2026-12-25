// The Mojo terminal (the mojo-terminal package) in a session, under solo where there is no desktop, on
// aretha's CPU path (no adapter): its shell's prompt drawn on the page; the page's keys reach the shell
// through solo, the window and the pty (a command's output in a file); a screen scrolled by output (its
// rows moved, not drawn again) shows what the same screen painted whole shows; a program mid-update is
// not shown half drawn, and one that never ends its update is shown all the same; a cursor that only
// moves is shown where it went; a row selected with the pointer is copied (/dev/clip, then the
// browser's clipboard) and pasted back into a command; `exit` ends the shell, the terminal, then solo.
// Usage: [DOLLY_BROWSER=firefox] node demos/mojo-terminal/test/terminal-browser.mjs
import assert from "node:assert/strict";
import { delay, demoTest, framePoint } from "../../browser.mjs";
import { browsers } from "../../browsers.mjs";
import { pixels, until, windowSession } from "../../cher/test/windows.mjs";

// The terminal's text, the kernel's terminal's colour, and its cursor's.
const ink = [0xe8, 0xe3, 0xd7], accent = [0xf2, 0xd4, 0x5c];
const red = [220, 0, 0], blue = [0, 0, 220], green = [0, 200, 0];
const block = ([r, g, b]) => `\\033[48;2;${r};${g};${b}m        \\033[0m`;
const top = { x: 0, y: 0, width: 400, height: 60 };
// Firefox's clipboard testing pref lets the page read a paste without a prompt.
const launch = { chromium: [], firefox: { "dom.events.testing.asyncClipboard": true } };

for (const browser of browsers) await demoTest("mojo terminal", { image: "system", browser, launch: launch[browser], timeout: 300_000 },
  async ({ server, open }) => {
  const { page, submit, text } = await open(await windowSession(server, ["mojo-terminal", "whitney-fonts"]));
  const ended = submit("mkdir -p /tmp/ws; export DOLLY_WINDOWS=/dev/win; solo & solo=$!; terminal; status=$?; kill $solo; wait $solo; test $status = 0");
  ended.catch(() => {});
  const count = async (colour, box = top) => (await pixels(page, [colour], box))[0];
  // The frame as one number, once it has kept still for half a second.
  const hash = () => page.evaluate(async () => (await __dolly.frame()).data.reduce((hash, byte) => (hash * 31 + byte) >>> 0, 0));
  const still = async () => {
    for (let last = await hash(); ;) {
      await delay(500);
      const now = await hash();
      if (now === last) return now;
      last = now;
    }
  };
  const line = async command => { await page.keyboard.type(command); await page.keyboard.press("Enter"); };
  await page.waitForFunction(() => __dolly.transport.graphicsActive(), undefined, { timeout: 60_000, polling: 50 });
  await until("the prompt drawn at the screen's size", async () => await page.evaluate(() => document.querySelector("#display").width === innerWidth) &&
    await count(ink) > 20 && await count(ink, { x: 0, y: 32, width: 400, height: 100 }) === 0); // The kernel's terminal has more lines.
  await line("echo $((6 * 7)) > /tmp/ws/answer");
  // Output that scrolls the screen many times, a green block its last, then the same screen painted
  // whole: the font a pixel larger and back.
  await line(`ls -R /usr | head -300; printf '${block(green)}\\n'`);
  await until("the listing's end", async () => await count(green, null) > 20);
  const scrolled = await still();
  await page.keyboard.press("Control+Equal");
  await until("the font's size changed", async () => await hash() !== scrolled);
  await still();
  await page.keyboard.press("Control+Minus");
  await until("the scrolled screen, the same as painted whole", async () => await hash() === scrolled, 10_000);
  // A program mid-update (synchronized output, mode 2026) is never shown half drawn: a red block, then 0.4 s
  // later a blue one, in one hold; no frame shows the red without the blue. (Under load a frame can
  // be read after the hold, which passes: the check can miss, never falsely fail.)
  await line(`printf '\\033[H\\033[2J\\033[?2026h${block(red)}'; sleep 0.4; printf '${block(blue)}\\033[?2026l\\n'`);
  await until("the held update, when its hold ended", async () => {
    const [reds, blues] = await pixels(page, [red, blue], top);
    assert.ok(reds < 20 || blues > 20, "a held update was shown half drawn");
    return blues > 20 && reds > 20;
  });
  // A hold the program never ends is let go after a second, as Ghostty's: the green block shows while
  // the program still holds, waiting for a line.
  await line(`printf '\\033[H\\033[2J\\033[?2026h${block(green)}'; read held; printf '\\033[?2026l'`);
  await until("the hold let go", async () => await count(green) > 20);
  await page.keyboard.press("Enter");
  // A cursor that only moves, no cell written (Neovim's past a space typed in its command line), is
  // shown where it went: the accent's pixels on the top row's right, none at its start.
  await line("printf '\\033[H\\033[2J'; sleep 0.5; printf '\\033[30C'; read moved");
  await until("the cursor moved alone, where it went", async () => await count(accent, { x: 200, y: 0, width: 200, height: 30 }) > 20 &&
    await count(accent, { x: 0, y: 0, width: 100, height: 30 }) < 20 && await count(ink, { x: 0, y: 0, width: 400, height: 30 }) === 0);
  await page.keyboard.press("Enter");
  // A word alone on the top row, selected along it with the pointer: copied to /dev/clip, which the
  // page offers to the browser's clipboard; then pasted into a command with the paste chord.
  await line("printf '\\033[H\\033[2J'; echo pasted-ok");
  await until("the word alone on its row", async () => await count(ink, { x: 200, y: 0, width: 400, height: 16 }) === 0 && await count(ink, { x: 0, y: 0, width: 200, height: 16 }) > 20);
  await still();
  await page.evaluate(() => { delete document.documentElement.dataset.clipboardCopy; });
  const [left, row] = await framePoint(page, 2, 6), [right] = await framePoint(page, 600, 6);
  await page.mouse.move(left, row);
  await page.mouse.down();
  await page.mouse.move(right, row, { steps: 8 });
  await page.mouse.up();
  await page.waitForFunction(() => document.documentElement.dataset.clipboardCopy === "copied");
  await page.keyboard.type("echo ");
  const typed = await still();
  await page.keyboard.press("Control+Shift+V");
  await until("the paste drawn", async () => await hash() !== typed);
  await still();
  await line(" > /tmp/ws/pasted");
  // A paste longer than the pty's input (4096 bytes) comes whole, as the program reads.
  await page.evaluate(() => { delete document.documentElement.dataset.clipboardCopy; });
  await line("seq 1 3000 > /dev/clip");
  await page.waitForFunction(() => document.documentElement.dataset.clipboardCopy === "copied");
  await line("cat > /tmp/ws/long");
  await still();
  await page.keyboard.press("Control+Shift+V");
  await still();
  await page.keyboard.press("Control+D");
  await line("exit");
  assert.equal(await ended, 0, await text());
  assert.equal(await submit("grep -qx 42 /tmp/ws/answer"), 0, "the keys reached the shell");
  assert.equal(await submit("seq 1 3000 | cmp - /tmp/ws/long"), 0, "the long paste came whole");
  assert.equal(await submit("grep -qx pasted-ok /tmp/ws/pasted"), 0, "the copy was pasted");
});
