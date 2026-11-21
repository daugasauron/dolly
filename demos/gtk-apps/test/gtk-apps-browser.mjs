// Mousepad, galculator, GPicView, PCManFM and Emacs on x11-desktop: amy installs them from xterm's
// shell, with their desktop entries and icons, and twm places each window
// where the pointer clicks. The page's keyboard reaches galculator through
// the X server and GTK 3: 6*7 is displayed as the number 42 is. Mousepad
// opens a file the shell wrote; a click of the pointer puts its caret at the
// end of the line, where the keyboard types, and Ctrl+S saves, without a
// question about its own change. GPicView shows a picture and enlarges it at
// a key. PCManFM shows a directory, starts Mousepad for its text file at a
// double click and makes a directory. Emacs's GTK window edits and saves a
// file. The shell then ends the server, and the terminal's shell reads the
// files and finds the directory.
// Usage: [DOLLY_BROWSER=firefox] node demos/gtk-apps/test/gtk-apps-browser.mjs
import { mkdir } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, framePoint, shellPrompt, snapshotDisplay } from "../../browser.mjs";

const evidence = new URL("../../../build/gtk-apps-evidence/", import.meta.url).pathname;
const width = 1600, height = 900;
// Where twm puts each window's frame, and a box inside each window's contents.
const calculator = { place: [560, 30], inside: [570, 60, 320, 150] };
// asked is where its question about a changed file would be drawn, below the text.
const editor = { place: [860, 30], inside: [870, 60, 400, 320], text: [870, 88], asked: [960, 250, 300, 100] };
// picture is the middle of the viewer's window, where it draws a small picture on white.
const viewer = { place: [560, 420], inside: [570, 450, 300, 100], picture: [760, 560, 260, 200] };
// file is the first icon of the manager's folder view and blank a place below the icons;
// launched is the window of the program it starts.
const manager = { place: [900, 360], inside: [1120, 560, 380, 200], file: [1105, 480], blank: [1340, 700] };
const launched = { place: [560, 640], inside: [570, 700, 300, 150] };
// Emacs's window covers the top of xterm's: line is the first line of its buffer, below the tool bar.
const emacs = { place: [40, 30], inside: [60, 110, 300, 150], line: [340, 123] };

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
// Where the page shows the middle of the X frame's pixel (x, y).
const at = (page, x, y) => framePoint(page, x + 0.5, y + 0.5);
// X maps keys, not characters: a shifted character is Shift and its key.
const shifted = { ">": "Period", "$": "Digit4", "(": "Digit9", ")": "Digit0", "*": "Digit8", "&": "Digit7", "+": "Equal" };
async function type(page, text) {
  for (const character of text) {
    if (shifted[character]) await page.keyboard.press(`Shift+${shifted[character]}`);
    else if (/[A-Z]/.test(character)) await page.keyboard.press(`Shift+Key${character}`);
    else await page.keyboard.press(character === " " ? "Space" : character === "\n" ? "Enter" : character);
  }
}
// twm names a new window at the screen's corner until a click places it.
async function placed(page, { place, inside }, name) {
  const corner = [0, 0, 70, 22], unplaced = (await region(page, corner)).digest;
  return async () => {
    await until(async () => (await region(page, corner)).digest !== unplaced, 240, () => `twm never asked where ${name}'s window goes`);
    await page.mouse.move(...await at(page, ...place));
    await delay(300);
    await page.mouse.click(...await at(page, ...place));
    // GTK has drawn its window when it is lit and a second later the same.
    let last;
    await until(async () => {
      const before = last;
      last = await region(page, inside);
      await delay(500);
      return last.lit > inside[2] * inside[3] / 2 && last.digest === before?.digest;
    }, 240, () => `${name} drew no window`);
  };
}

for (const browser of browsers) await demoTest("gtk-apps", { image: "x11-desktop", timeout: 900_000, browser }, async ({ open }) => {
  await mkdir(evidence, { recursive: true });
  const { page, run, prompt } = await open({ prompt: null, policy: { rules: [] } });
  await page.waitForFunction(([width, height]) => __dolly.transport.graphicsActive() &&
    document.querySelector("#display").width === width && document.querySelector("#display").height === height,
  [width, height], { timeout: 120_000, polling: 100 });
  // xterm's window, which the session places at +40+300, shows Slop's prompt.
  const shell = [42, 320, 484, 316];
  await until(async () => (await region(page, shell)).lit > 100, 240, () => "no prompt in xterm");
  const toShell = async () => { await page.mouse.move(...await at(page, 300, 625)); await delay(300); };
  await toShell();

  let appears = await placed(page, calculator, "galculator");
  const started = performance.now();
  await type(page, "mkdir /tmp/files; echo dolly > /tmp/files/note.txt; echo dolly > /tmp/files/emacs.txt; amy install mousepad galculator gpicview pcmanfm emacs-gtk > /tmp/amy-gtk-apps 2>&1; galculator &\n");
  await appears();
  console.log(`gtk-apps ${browser}: all installed and galculator's window drawn in ${((performance.now() - started) / 1000).toFixed(1)}s`);
  // The keyboard goes to the window under the pointer.
  await page.mouse.move(...await at(page, calculator.inside[0] + 100, calculator.inside[1] + 20));
  await delay(500);
  // Its display after 6*7 is drawn as after the keys 4 and 2, and 42-42 is drawn otherwise.
  const shows = async keys => {
    const before = (await region(page, calculator.inside)).digest;
    await type(page, keys);
    await until(async () => (await region(page, calculator.inside)).digest !== before, 60, () => `galculator showed nothing after ${JSON.stringify(keys)}`);
    await delay(500);
    return (await region(page, calculator.inside)).digest;
  };
  const typed = await shows("42"), nothing = await shows("-42\n"), product = await shows("6*7\n");
  await page.screenshot({ path: `${evidence}${browser}-galculator.png` });
  if (product !== typed || nothing === typed) throw new Error("galculator's display of 6*7 is not its display of 42");

  await toShell();
  appears = await placed(page, editor, "Mousepad");
  const opened = performance.now();
  await type(page, "mousepad /tmp/files/note.txt &\n");
  await appears();
  console.log(`gtk-apps ${browser}: Mousepad's window drawn in ${((performance.now() - opened) / 1000).toFixed(1)}s`);
  // A click right of the file's one line puts the caret at its end.
  await page.mouse.click(...await at(page, editor.text[0] + 400, editor.text[1]));
  await delay(500);
  const text = (await region(page, editor.inside)).digest;
  await type(page, " 42");
  await until(async () => (await region(page, editor.inside)).digest !== text, 60, () => "Mousepad showed nothing typed");
  const blank = (await region(page, editor.asked)).digest;
  await page.keyboard.press("Control+KeyS");
  // GLib's file monitor reads the file's state every five seconds: Mousepad
  // does not take its own save for another program's and ask to reload.
  await delay(7000);
  await page.screenshot({ path: `${evidence}${browser}-mousepad.png` });
  if ((await region(page, editor.asked)).digest !== blank) throw new Error("Mousepad asked about its own save");

  // GPicView shows its own icon, 48 pixels wide, in the middle of its window, and + enlarges it.
  await toShell();
  appears = await placed(page, viewer, "GPicView");
  await type(page, "gpicview /usr/share/icons/hicolor/48x48/apps/gpicview.png &\n");
  await appears();
  const painted = async () => { await snapshotDisplay(page); return page.evaluate(([x, y, w, h]) => {
    const data = displaySnapshot.getContext("2d").getImageData(x, y, w, h).data;
    let count = 0;
    for (let i = 0; i < data.length; i += 4) count += data[i] + data[i + 1] + data[i + 2] < 700;
    return count;
  }, viewer.picture); };
  const small = await painted();
  if (small < 1000) throw new Error(`GPicView painted ${small} pixels of its picture`);
  await page.mouse.move(...await at(page, viewer.picture[0], viewer.picture[1]));
  await delay(500);
  await type(page, "++");
  await until(async () => await painted() > small * 1.2, 60, async () => `GPicView's picture is ${await painted()} pixels after +, ${small} before`);
  await page.screenshot({ path: `${evidence}${browser}-gpicview.png` });

  // PCManFM shows the directory. A double click on its first file starts the program that the
  // file's type names, Mousepad, in a window of its own; Ctrl+Shift+N and a name make a directory.
  await toShell();
  appears = await placed(page, manager, "PCManFM");
  await type(page, "pcmanfm /tmp/files &\n");
  await appears();
  appears = await placed(page, launched, "the program PCManFM starts");
  await page.mouse.dblclick(...await at(page, ...manager.file));
  await appears();
  await page.mouse.click(...await at(page, ...manager.blank));
  await delay(500);
  await page.keyboard.press("Control+Shift+KeyN");
  await delay(3000);
  await type(page, "made\n");
  await delay(3000);
  await page.screenshot({ path: `${evidence}${browser}-pcmanfm.png` });

  // Emacs in its GTK window: a click puts point at the end of the file's line, the keyboard
  // types there, and C-x C-s saves.
  await toShell();
  appears = await placed(page, emacs, "Emacs");
  await type(page, "emacs-gtk /tmp/files/emacs.txt &\n");
  await appears();
  await page.mouse.click(...await at(page, ...emacs.line));
  await delay(1000);
  await type(page, " emacs");
  await page.keyboard.press("Control+KeyX");
  await page.keyboard.press("Control+KeyS");
  await delay(3000);
  await page.screenshot({ path: `${evidence}${browser}-emacs.png` });

  await toShell();
  await type(page, "kill $(cat /tmp/.X0-pid)\n");
  await prompt(shellPrompt);
  await run("grep -qx 'dolly 42' /tmp/files/note.txt && test -d /tmp/files/made && grep -qx 'dolly emacs' /tmp/files/emacs.txt");
  await run("for name in org.xfce.mousepad galculator gpicview system-file-manager emacs; do test -s /usr/share/icons/hicolor/48x48/apps/$name.png || exit 1; done");
  await run("for name in org.xfce.mousepad galculator gpicview pcmanfm emacs; do test -s /usr/share/applications/$name.desktop || exit 1; done");
});
