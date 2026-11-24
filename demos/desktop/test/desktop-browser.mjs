// The desktop image: IceWM's taskbar and the wallpaper are drawn in Dolly's
// colours, the pointer is the page's cursor in the shape X asks for, Super+Enter opens Ghostty, whose shell takes the page's keys, and
// Super+P opens amy-gui, which lists the packages, filters them to those with a
// window of their own, takes the browser's clipboard as its search (galculator)
// and installs it; the text copied in its field is the browser's then. IceWM's menu then holds the application the package brought
// (icewm-menu-fdo writes it from the desktop entry) and starts it, the
// launcher starts it by a part of its name, the taskbar's buttons start
// PCManFM and Mousepad, which the image holds, and amy-gui removes galculator
// again. The shell of the page reads what Ghostty's shell wrote once the
// server ends.
// Usage: [DOLLY_BROWSER=firefox] node demos/desktop/test/desktop-browser.mjs
import assert from "node:assert/strict";
import { mkdir } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, framePoint, shellPrompt, snapshotDisplay } from "../../browser.mjs";

const evidence = new URL("../../../build/desktop-evidence/", import.meta.url).pathname;
const width = 1600, height = 900;
// IceWM places Ghostty, the first window, under the taskbar's left end, where
// its taskbar button is the first, and amy-gui where the configuration says
// (~/.icewm/winoptions): its contents start under a title bar of 22 pixels.
const terminal = [8, 50, 780, 560], terminalButton = [520, 11], packages = { x: 761, y: 143 };
// In amy-gui: its search field, the first row's name, the names below it, and the first row's button.
const search = [packages.x + 250, packages.y + 22], first = [packages.x + 10, packages.y + 44, 195, 26];
const below = [packages.x + 10, packages.y + 110, 195, 480], press = [packages.x + 762, packages.y + 61];
// The menu bar of the file manager's window, where IceWM puts it.
const filesMenu = [968, 420, 330, 26];
const x11Filter = [packages.x + 643, packages.y + 22];
// Pixels of the frame's box near the colour [r, g, b], within a distance of tolerance.
const near = async (page, [x, y, w, h], [r, g, b], tolerance = 12) => { await snapshotDisplay(page); return page.evaluate(([x, y, w, h, r, g, b, tolerance]) => {
  const data = displaySnapshot.getContext("2d").getImageData(x, y, w, h).data;
  let count = 0;
  for (let i = 0; i < data.length; i += 4) count += Math.abs(data[i] - r) + Math.abs(data[i + 1] - g) + Math.abs(data[i + 2] - b) < tolerance;
  return count;
}, [x, y, w, h, r, g, b, tolerance]); };
// Waits for a condition; what the page showed when it never came is kept beside the other pictures.
let shown = null;
async function until(condition, tries, failure) {
  for (let tried = 0; !await condition(); tried++) {
    if (tried > tries) {
      await shown?.screenshot({ path: `${evidence}failed.png` });
      throw new Error(await failure());
    }
    await delay(500);
  }
}
// Where the page shows the middle of the X frame's pixel (x, y).
const at = (page, x, y) => framePoint(page, x + 0.5, y + 0.5);
// A click as a hand makes it: the pointer arrives, the button goes down and
// comes up a moment later. IceWM holds a press on a window to raise it and
// replays it to the client; a release in the same instant never reached
// amy-gui, whose button then stayed pressed.
async function click(page, [x, y]) {
  await page.mouse.move(...await at(page, x, y));
  await delay(400);
  await page.mouse.down();
  await delay(120);
  await page.mouse.up();
}
// The pointer is the page's cursor, which no screenshot holds: the cursor the
// browser draws over the display, once the pointer rests at a frame's pixel.
async function cursorAt(page, [x, y]) {
  await page.mouse.move(...await at(page, x, y));
  await delay(700);
  return page.evaluate(() => getComputedStyle(document.querySelector("#display")).cursor);
}
// X maps keys, not characters: a shifted character is Shift and its key.
const shifted = { ">": "Period", "$": "Digit4", "(": "Digit9", ")": "Digit0", "&": "Digit7", "|": "Backslash", "!": "Digit1", "{": "BracketLeft", "}": "BracketRight", "\"": "Quote" };
async function type(page, text) {
  for (const character of text) {
    if (shifted[character]) await page.keyboard.press(`Shift+${shifted[character]}`);
    else if (/[A-Z]/.test(character)) await page.keyboard.press(`Shift+Key${character}`);
    else await page.keyboard.press(character === " " ? "Space" : character === "\n" ? "Enter" : character);
  }
}
const ground = [0x26, 0x26, 0x26], text = [0xe8, 0xe3, 0xd7], accent = [0xf2, 0xd4, 0x5c];

// Firefox reads and writes its clipboard for a test under this preference.
for (const browser of browsers) await demoTest("desktop", { image: "desktop", timeout: 900_000, browser,
  launch: browser === "firefox" ? { "dom.events.testing.asyncClipboard": true } : undefined }, async ({ open }) => {
  await mkdir(evidence, { recursive: true });
  const started = performance.now();
  const { page, run, prompt } = await open({ prompt: null, policy: { rules: [] } });
  shown = page;
  await page.waitForFunction(([width, height]) => __dolly.transport.graphicsActive() &&
    document.querySelector("#display").width === width && document.querySelector("#display").height === height,
  [width, height], { timeout: 120_000, polling: 100 });
  // The taskbar with the first workspace's button in the accent, and under it
  // the wallpaper: its small moon in the accent on the ground.
  await until(async () => await near(page, [0, 0, 400, 24], accent) > 200 && await near(page, [1140, 200, 90, 90], accent) > 1500 &&
    await near(page, [1000, 300, 240, 100], ground) > 20_000, 240, () => "no taskbar and wallpaper");
  const desktop = performance.now();
  const cursors = { wallpaper: await cursorAt(page, [1300, 800]), taskbar: await cursorAt(page, [900, 11]) };
  await page.screenshot({ path: `${evidence}${browser}-desktop.png` });
  // PCManFM's desktop shows ~/Desktop's launchers: the first one's icon is a white sheet.
  assert.ok(await near(page, [40, 60, 40, 50], [245, 245, 245], 60) > 300, "no launcher on the desktop");

  // IceWM's menu: the item under the pointer is the chosen one, the third as the first.
  await click(page, [20, 11]);
  await delay(1200);
  await page.mouse.move(...await at(page, 60, 62));
  await page.mouse.move(...await at(page, 62, 88));
  await delay(1000);
  assert.ok(await near(page, [24, 79, 138, 18], accent, 30) > 1500, "the menu's third item is not the chosen one");
  assert.ok(await near(page, [24, 29, 138, 18], accent, 30) < 500, "the menu's first item is still the chosen one");
  await click(page, [1000, 600]);
  await delay(800);

  // A double click on a launcher starts its program and asks nothing: Mousepad's window, with a
  // title's three buttons. The second maximizes it and restores it, the third closes it.
  // (Its menu bar, right of the desktop's launchers, whose pictures hold the accent too.)
  const mousepadMenu = [100, 52, 200, 20];
  await page.mouse.move(...await at(page, 60, 85));
  await delay(400);
  // (A hand's double click: presses and releases apart, as the server reads them.)
  for (const pause of [70, 90, 70, 0]) { await (pause === 90 || pause === 0 ? page.mouse.up() : page.mouse.down()); await delay(pause); }
  await until(async () => await near(page, mousepadMenu, accent, 30) > 60, 60, () => "the launcher did not open Mousepad");
  await delay(1500);
  await click(page, [608, 37]);
  await delay(2000);
  await page.screenshot({ path: `${evidence}${browser}-maximized.png` });
  assert.ok(await near(page, [1570, 30, 28, 14], accent, 30) > 20, "Mousepad's window was not maximized");
  // (Restored first: Mousepad opens next time as it was closed.)
  await click(page, [1566, 37]);
  await delay(2000);
  assert.ok(await near(page, [1570, 30, 28, 14], accent, 30) === 0, "Mousepad's window was not restored");
  await click(page, [630, 37]);
  await until(async () => await near(page, mousepadMenu, accent, 30) === 0, 40, () => "the title's button did not close Mousepad");

  // Super+Enter: Ghostty, focused; its greeting names the image in the accent.
  await page.mouse.move(...await at(page, 800, 700));
  await page.keyboard.press("Meta+Enter");
  // (Its greeting's words, right of the desktop's launchers, which hold the accent too.)
  await until(async () => await near(page, [95, 110, 400, 100], text, 30) > 50, 240, () => "no Ghostty window");
  const ghostty = performance.now();
  // Ghostty's shell runs a command and then colours cells as nothing else here does, each time another colour.
  let commands = 0;
  const shell = async command => {
    const done = [1, 200, 40 * ++commands];
    await type(page, `clear; ${command}; printf '\\033[48;2;${done.join(";")}m    \\033[0m\\n'\n`);
    await until(async () => await near(page, terminal, done) > 200, 120, () => `Ghostty's shell did not finish ${command}`);
  };
  await shell("test ! -e /usr/bin/galculator && icewm-menu-fdo --no-sub-cats | grep -c -i galculator > /tmp/menu-before");
  cursors.terminal = await cursorAt(page, [400, 400]);

  // Super+P: amy-gui lists the packages, their names in the text's colour.
  await page.keyboard.press("Meta+p");
  await until(async () => await near(page, below, text, 60) > 150, 240, () => "amy-gui lists no packages");
  const listed = performance.now();
  // An arrow over the wallpaper, the taskbar and amy-gui's list, the I-beam
  // over the terminal's text and a text field: X's cursors as the page's.
  cursors.list = await cursorAt(page, [packages.x + 400, packages.y + 300]);
  cursors.field = await cursorAt(page, search);
  console.log(`desktop ${browser}: the page's cursor: ${JSON.stringify(cursors)}`);
  assert.deepEqual(cursors, { wallpaper: "default", taskbar: "default", terminal: "text", list: "default", field: "text" });
  await page.screenshot({ path: `${evidence}${browser}-packages.png` });
  // Its filter leaves the packages that bring a program with a window of its
  // own (amy applications names them): a search for "libdolly" finds libraries alone (an application may name its libraries), and
  // none of them with the filter on.
  await click(page, search);
  await delay(1000);
  await type(page, "libdolly");
  const named = async () => await near(page, first, text, 60) + await near(page, first, accent, 30);
  await until(async () => await named() > 20, 60, () => "the search for lib found no package");
  await click(page, x11Filter);
  await until(async () => await named() === 0, 60, () => "the filter for X11 applications left a library");
  await page.screenshot({ path: `${evidence}${browser}-filtered.png` });
  await click(page, x11Filter);
  await until(async () => await named() > 20, 60, () => "the list did not come back");
  // The search leaves galculator, the one row; its button installs it, and an
  // installed package's name is in the accent.
  await delay(3000);
  await click(page, search);
  await delay(1500);
  // The browser's clipboard is X's (x11-clipboard): the user's paste is the
  // field's Ctrl+V, and the text it asks the selection for is the browser's.
  await page.evaluate(() => navigator.clipboard.writeText("galculator"));
  await page.keyboard.press("Control+a");
  await page.keyboard.press("Control+v");
  await until(async () => await near(page, below, text, 30) === 0 && await near(page, first, text, 30) > 20, 60, () => "the search did not leave one package");
  await click(page, press);
  await until(async () => await near(page, first, accent, 30) > 20, 480, () => "amy-gui did not install galculator");
  const installed = performance.now();
  // And X's is the browser's: the field's text, selected and copied there.
  await page.evaluate(() => navigator.clipboard.writeText("something else"));
  await click(page, search);
  await delay(500);
  await page.keyboard.press("Control+a");
  await page.keyboard.press("Control+c");
  await until(() => page.evaluate(() => navigator.clipboard.readText()).then(text => text === "galculator"), 20,
    async () => `the browser's clipboard holds ${await page.evaluate(() => navigator.clipboard.readText())} after a copy in amy-gui`);
  await page.screenshot({ path: `${evidence}${browser}-installed.png` });

  // The menu holds the application now: Super+Space, Applications, Utility, galculator.
  await page.keyboard.press("Meta+Space");
  await delay(1000);
  for (const key of "aug") { await page.keyboard.press(key); await delay(1500); }
  await delay(5000);
  // So does the launcher: Super+D, a part of its name, Enter.
  await page.keyboard.press("Meta+d");
  await delay(2000);
  await type(page, "galc\n");
  await delay(6000);
  await page.screenshot({ path: `${evidence}${browser}-galculator.png` });
  // Ghostty's taskbar button gives it the keyboard back; its shell counts the
  // two galculators and ends them.
  await click(page, terminalButton);
  await delay(1500);
  await shell("icewm-menu-fdo --no-sub-cats | grep -c -i galculator > /tmp/menu-after; ps | awk '$4 == \"galculator\"' | grep -c . > /tmp/galculators; " +
    "for pid in $(ps | awk '$4 == \"galculator\" { print $1 }'); do kill $pid; done");

  // The taskbar's buttons start the file manager and the editor the image holds.
  await click(page, [144, 11]);
  await delay(4000);
  await click(page, [192, 11]);
  await delay(5000);
  await page.screenshot({ path: `${evidence}${browser}-programs.png` });
  assert.ok(await near(page, filesMenu, accent, 30) > 50, "no file manager window");
  await click(page, terminalButton);
  await delay(1500);
  // (The file manager's window is the desktop's process, which stays.)
  await shell("ps | awk '$4 == \"mousepad\"' | grep -c . > /tmp/started; kill $(ps | awk '$4 == \"mousepad\" { print $1 }')");

  // amy-gui removes it: its files and its menu entry are gone.
  await click(page, press);
  await until(async () => await near(page, first, accent, 30) === 0 && await near(page, first, text, 30) > 20, 240, () => "amy-gui did not remove galculator");
  await click(page, terminalButton);
  await delay(1500);
  await shell("test ! -e /usr/bin/galculator && icewm-menu-fdo --no-sub-cats | grep -c -i galculator > /tmp/menu-removed");
  await page.screenshot({ path: `${evidence}${browser}-removed.png` });
  console.log(`desktop ${browser}: taskbar and wallpaper ${((desktop - started) / 1000).toFixed(1)}s after navigation, ` +
    `Ghostty's window ${((ghostty - desktop) / 1000).toFixed(1)}s after Super+Enter, amy-gui's list ` +
    `${((listed - ghostty) / 1000).toFixed(1)}s after Super+P and a command, galculator installed in ${((installed - listed) / 1000).toFixed(1)}s`);

  await type(page, "kill $(cat /tmp/.X0-pid)\n");
  await prompt(shellPrompt);
  await run("test \"$(cat /tmp/menu-before)\" = 0 && test \"$(cat /tmp/menu-after)\" = 1 && test \"$(cat /tmp/menu-removed)\" = 0");
  await run("test \"$(cat /tmp/galculators)\" = 2");
  await run("test \"$(cat /tmp/started)\" = 1");
});
