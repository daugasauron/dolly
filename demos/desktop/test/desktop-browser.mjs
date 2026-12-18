// The desktop image: IceWM's taskbar and the wallpaper are drawn in Dolly's
// colours, and Ladybird opens with them at its home page, the demos page of the
// release the image is built for (served here as one colour); IceWM's menu
// answers while it waits for the page, and its close button leaves the desktop
// as it was. The pointer is the page's cursor in the shape X asks for, each key
// of the README's table does what it says, Ctrl+Alt+Enter opens Ghostty, whose shell takes the page's keys, and a
// second Ghostty beside it with a shell of its own, Ctrl+Alt+B opens Ladybird
// as an X window at its home page, where an address typed into
// its bar and a click on a link open pages of this test's server, and the
// taskbar's Ladybird, the desktop's Ladybird and the menu's Ladybird start it too, and
// Ctrl+Alt+P opens amy-gui on its packages, whose w leaves those with a window of their own, takes
// the browser's clipboard as its search (galculator) and installs it, which opens it; the
// text copied in its field is the browser's then. IceWM's menu then holds the application the package brought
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
import { copyBesideDolly, pasteBesideDolly } from "../../../test/browser.mjs";
import { amyTop, closeStartBrowser, demosColour, demosPage, serveDemosPage, startBrowser } from "./gpu-desktop.mjs";

const evidence = new URL("../../../build/desktop-evidence/", import.meta.url).pathname;
const width = 1600, height = 900;
// IceWM places Ghostty, the first window, under the taskbar's left end, where
// its taskbar button is the first, and amy-gui where the configuration says
// (~/.icewm/winoptions): its contents start under a title bar of 22 pixels.
const terminal = [8, 50, 780, 560], terminalButton = [573, 11], packages = { x: 761, y: 143 };
// In amy-gui: "amy" (a click there leaves the search, its text kept), its search field, the first
// row's name, the names below it, and the first row's buttons: install, and remove once installed.
const amy = [packages.x + 24, packages.y + 21], search = [packages.x + 350, packages.y + 21];
const first = [packages.x + 40, packages.y + 100, 195, 30], below = [packages.x + 40, packages.y + 136, 195, 380];
const install = [packages.x + 680, packages.y + 117], remove = [packages.x + 765, packages.y + 117];
// Where IceWM puts the file manager's window, its menu bar among them.
const filesMenus = [900, 380, 700, 200];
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
// A hand's double click: presses and releases apart, as the server reads them.
async function doubleClick(page, [x, y]) {
  await page.mouse.move(...await at(page, x, y));
  await delay(400);
  for (const pause of [70, 90, 70, 0]) { await (pause === 90 || pause === 0 ? page.mouse.up() : page.mouse.down()); await delay(pause); }
}
// The pointer is the page's cursor, which no screenshot holds: the cursor the
// browser draws over the display, once the pointer rests at a frame's pixel.
async function cursorAt(page, [x, y]) {
  await page.mouse.move(...await at(page, x, y));
  await delay(700);
  return page.evaluate(() => getComputedStyle(document.querySelector("#display")).cursor);
}
// X maps keys, not characters: a shifted character is Shift and its key. A key every 20 ms, as
// gpu-desktop.mjs types, so the desktop reads them before the page's records fill: a command cut
// short in Ghostty failed run 4 of ten on 10 December. A drop while typing is an error.
const shifted = { ">": "Period", "$": "Digit4", "(": "Digit9", ")": "Digit0", "&": "Digit7", "|": "Backslash", "!": "Digit1", "{": "BracketLeft", "}": "BracketRight", "\"": "Quote", ":": "Semicolon" };
async function type(page, text) {
  const dropped = () => page.evaluate(() => Number(document.documentElement.dataset.inputDropped ?? 0));
  const before = await dropped();
  for (const character of text) {
    if (shifted[character]) await page.keyboard.press(`Shift+${shifted[character]}`);
    else if (/[A-Z]/.test(character)) await page.keyboard.press(`Shift+Key${character}`);
    else await page.keyboard.press(character === " " ? "Space" : character === "\n" ? "Enter" : character);
    await delay(20);
  }
  const after = await dropped();
  if (after !== before) throw new Error(`the page dropped ${after - before} input records while typing`);
}
const ground = [0x26, 0x26, 0x26], text = [0xe8, 0xe3, 0xd7], accent = [0xf2, 0xd4, 0x5c];
// Ladybird's window, maximized under the taskbar in IceWM's frame (its 22 pixel title bar): its address
// bar, and the page under its header bar. IceWM places it as it likes: the taskbar's window buttons tell
// when it has opened.
const browserBar = [800, 112], browserPage = [0, 164, 1600, 736], tasks = [522, 0, 1078, 24];
// The desktop's launchers, by name (amy, Ghostty, Ladybird, Mousepad, PCManFM): Mousepad's and Ladybird's;
// the taskbar's Ladybird and the menu's second item.
const editorIcon = [60, 403], ladybirdIcon = [60, 297], ladybirdButton = [150, 11], ladybirdItem = [48, 63];
// The pages of this test's server Ladybird opens: a blue page with an orange link to a green one.
const requests = [];
const pages = {
  "first.html": `<!DOCTYPE html><body style="margin: 0; background: #2050c0">
    <a href="second.html" style="display: block; width: 600px; height: 200px; background: #e06010">next</a>`,
  "second.html": `<!DOCTYPE html><body style="margin: 0; background: #10a040">`,
};
async function serveSite(request, response, path, headers) {
  const [, name] = path.match(/^\/fixture\/desktop\/(.*)$/) ?? [];
  if (!(name in pages)) return false;
  requests.push(name);
  response.writeHead(200, { ...headers, "content-type": "text/html", "access-control-allow-origin": "*" });
  response.end(pages[name]);
  return true;
}
// The taskbar's ink: its window buttons' icons and names, what is neither its ground nor a pressed button's.
const taskbarInk = async page => tasks[2] * tasks[3] - await near(page, tasks, ground, 10) - await near(page, tasks, [0x30, 0x30, 0x2e], 10);
// The share of the browser's page in a colour.
const pageShare = async (page, colour) => await near(page, browserPage, colour) / (browserPage[2] * browserPage[3]);

// The page's own HTTP policy, which lets Ladybird reach the sites of its bookmarks.
for (const browser of browsers) await demoTest("desktop", { image: "desktop", timeout: 1_200_000, browser, server: { handle: serveSite } },
  async ({ open, server }) => {
  await mkdir(evidence, { recursive: true });
  requests.length = 0;
  const started = performance.now(), responses = [];
  let serve;
  const served = new Promise(resolve => { serve = resolve; });
  const { page, run, prompt } = await open({ prompt: null, setup: async page => {
    page.on("response", response => responses.push([response.url(), response.status()]));
    await serveDemosPage(page, served);
  } });
  shown = page;
  await page.waitForFunction(([width, height]) => __dolly.transport.graphicsActive() &&
    document.querySelector("#display").width === width && document.querySelector("#display").height === height,
  [width, height], { timeout: 120_000, polling: 100 });
  // The taskbar with the first workspace's button in the accent, and under it
  // the wallpaper: its small moon in the accent on the ground.
  const moon = async () => await near(page, [1140, 200, 90, 90], accent) > 1500 && await near(page, [1000, 300, 240, 100], ground) > 20_000;
  await until(async () => await near(page, [0, 0, 400, 24], accent) > 200 && await moon(), 240, () => "no taskbar and wallpaper");
  const desktop = performance.now();
  // Ladybird's window, framed and focused, while its home page is held back; meanwhile IceWM's menu
  // answers. Then the page comes, its colour over Ladybird's, and the window's close button leaves the
  // desktop as it was.
  await startBrowser(page, browser);
  const windowShown = performance.now();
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
  const letThrough = performance.now();
  serve();
  await until(async () => await near(page, [0, 0, width, height], demosColour) > 500_000, 240, () => "Ladybird did not show its home page");
  const opened = performance.now();
  assert.ok(responses.some(([url]) => url === demosPage), `Ladybird did not ask for ${demosPage}`);
  await page.screenshot({ path: `${evidence}${browser}-start.png` });
  await closeStartBrowser(page, browser);
  // (No window's button on the taskbar, left of its clock: its ground alone.)
  await until(async () => await near(page, [522, 3, 930, 18], ground, 10) > 0.99 * 930 * 18 && await moon(), 60,
    () => "the desktop is not as it was once Ladybird closed");
  const cursors = { wallpaper: await cursorAt(page, [1300, 800]), taskbar: await cursorAt(page, [900, 11]) };
  await page.screenshot({ path: `${evidence}${browser}-desktop.png` });
  // PCManFM's desktop shows ~/Desktop's launchers: the editor's icon is a white sheet.
  assert.ok(await near(page, [editorIcon[0] - 20, editorIcon[1] - 25, 40, 50], [245, 245, 245], 60) > 300, "no launcher on the desktop");
  // Ctrl+Alt+1 to 4: that workspace, its taskbar button in the accent.
  for (const workspace of [4, 3, 2, 1]) {
    await page.keyboard.press(`Control+Alt+Digit${workspace}`);
    await until(async () => await near(page, [349 + 43 * (workspace - 1), 3, 34, 16], accent) > 300, 10,
      () => `Ctrl+Alt+${workspace} did not show workspace ${workspace}`);
  }


  // A double click on a launcher starts its program and asks nothing: Mousepad's window. Its
  // title's buttons and their keys: the second and Ctrl+Alt+F maximize and restore it, the first
  // and Ctrl+Alt+H minimize it (its taskbar button, the only one, brings it back), the third closes it.
  // (Its menu bar, right of the desktop's launchers, whose pictures hold the accent too.)
  const mousepadShown = async () => await near(page, [100, 52, 200, 20], accent, 30) > 60;
  const mousepadGone = async () => !await mousepadShown();
  const maximized = async () => await near(page, [1570, 30, 28, 14], accent, 30) > 20;
  const restored = async () => !await maximized();
  await doubleClick(page, editorIcon);
  await until(mousepadShown, 60, () => "the launcher did not open Mousepad");
  await delay(1500);
  await click(page, [608, 37]);
  await until(maximized, 10, () => "the title's button did not maximize Mousepad");
  await page.screenshot({ path: `${evidence}${browser}-maximized.png` });
  await click(page, [1566, 37]);
  await until(restored, 10, () => "the title's button did not restore Mousepad");
  await page.keyboard.press("Control+Alt+f");
  await until(maximized, 10, () => "Ctrl+Alt+F did not maximize Mousepad");
  // (Restored at the end: Mousepad opens next time as it was closed.)
  await page.keyboard.press("Control+Alt+f");
  await until(restored, 10, () => "Ctrl+Alt+F did not restore Mousepad");
  await click(page, [586, 37]);
  await until(mousepadGone, 10, () => "the title's button did not minimize Mousepad");
  await click(page, terminalButton);
  await until(mousepadShown, 10, () => "the taskbar's button did not bring Mousepad back");
  await page.keyboard.press("Control+Alt+h");
  await until(mousepadGone, 10, () => "Ctrl+Alt+H did not minimize Mousepad");
  await click(page, terminalButton);
  await until(mousepadShown, 10, () => "the taskbar's button did not bring Mousepad back");
  await click(page, [630, 37]);
  await until(mousepadGone, 40, () => "the title's button did not close Mousepad");

  // Ctrl+Alt+Enter: Ghostty, focused; its greeting names the image in the accent.
  await page.mouse.move(...await at(page, 800, 700));
  await page.keyboard.press("Control+Alt+Enter");
  // (Its greeting's words, right of the desktop's launchers, which hold the accent too.)
  await until(async () => await near(page, [95, 110, 400, 100], text, 30) > 50, 240, () => "no Ghostty window");
  const ghostty = performance.now();
  // Ghostty's shell runs a command and then colours cells as nothing else here does, each time another colour.
  let commands = 0;
  // (A step of 15 keeps each colour apart from the one before, within near()'s tolerance, for 17 commands.)
  const colour = () => [1, 200, 15 * ++commands];
  const colouring = done => `printf '\\033[48;2;${done.join(";")}m    \\033[0m\\n'`;
  const coloured = done => until(async () => await near(page, terminal, done) > 200, 120, () => `Ghostty's shell did not colour ${done}`);
  const shell = async command => {
    const done = colour();
    await type(page, `clear; ${command}; ${colouring(done)}\n`);
    await coloured(done);
    return done;
  };
  await shell("test ! -e /usr/bin/galculator && icewm-menu-fdo --no-sub-cats | grep -c -i galculator > /tmp/menu-before");
  cursors.terminal = await cursorAt(page, [400, 400]);

  // Ghostty's keys. Ctrl+= and Ctrl+- make its letters larger and smaller, Ctrl+0 as they were.
  await shell("echo abcdefghijklmnopqrstuvwxyz");
  const letters = () => near(page, terminal, text, 30);
  const size = await letters();
  for (const [chord, bigger] of [["Control+Equal", true], ["Control+Digit0", null], ["Control+Minus", false], ["Control+Digit0", null]]) {
    await page.keyboard.press(chord);
    await until(async () => bigger === null ? Math.abs(await letters() - size) < size * 0.05
      : bigger ? await letters() > size * 1.08 : await letters() < size * 0.92, 10, async () => `${chord} left Ghostty's letters at ${await letters()} pixels, from ${size}`);
  }
  // Shift+PageUp scrolls a page back, past the colour that ends a long output; Shift+PageDown forward to it.
  const end = await shell("seq 1 90");
  await page.keyboard.press("Shift+PageUp");
  await until(async () => await near(page, terminal, end) === 0, 10, () => "Shift+PageUp did not scroll Ghostty back");
  await page.keyboard.press("Shift+PageDown");
  await coloured(end);
  // Ctrl+Shift+V and Shift+Insert paste text copied beside Dolly; Ctrl+Insert copies a word a
  // double click selects, which pastes there. Keys alone, as a user's: no clipboard permission.
  for (const chord of ["Control+Shift+KeyV", "Shift+Insert"]) {
    const done = colour();
    await copyBesideDolly(page, `clear; ${colouring(done)}`);
    // Enter once the pasted command shows whole: its letters there, and as many a look later
    // (Firefox beside other tests: the paste came after an Enter sent half a second on).
    const lettered = () => near(page, [0, 0, width, height], text, 30), before = await lettered();
    let pasted = before;
    await page.keyboard.press(chord);
    await until(async () => { const last = pasted; pasted = await lettered(); return pasted > before && pasted === last; }, 20,
      () => `${chord} pasted nothing into Ghostty`);
    await page.keyboard.press("Enter");
    await coloured(done);
  }
  await shell("echo copied");
  await doubleClick(page, [31, 65]);
  await delay(500);
  await page.evaluate(() => { delete document.documentElement.dataset.clipboardCopy; });
  await page.keyboard.press("Control+Insert");
  await until(() => page.evaluate(() => document.documentElement.dataset.clipboardCopy === "copied"), 20,
    () => "Ghostty's Ctrl+Insert did not reach the browser's clipboard");
  assert.equal(await pasteBesideDolly(page), "copied");

  // A second Ctrl+Alt+Enter: another Ghostty, whose own shell (it lacks the first's variable) colours cells.
  await shell("FIRST=1");
  const screen = [0, 0, width, height], lettered = await near(page, screen, text, 30);
  await page.keyboard.press("Control+Alt+Enter");
  await until(async () => await near(page, screen, text, 30) > lettered + 50, 240, () => "no second Ghostty window");
  const second = colour();
  await type(page, `clear; test -z "$FIRST" && ${colouring(second)}\n`);
  await until(async () => await near(page, screen, second) > 200, 120, () => "the second Ghostty's shell did not colour its cells");
  // Its exit closes its window, and its taskbar button goes.
  const twoTerminals = await taskbarInk(page);
  await type(page, "exit\n");
  await until(async () => await taskbarInk(page) < twoTerminals - 150, 60, () => "the second Ghostty's window did not close");

  // Ladybird. Ctrl+Alt+B: its X window at its home page, its colour over the page, where the wallpaper's
  // ridges were, under a header bar in the desktop's colours.
  const homePage = async () => await pageShare(page, demosColour) > 0.8;
  // A start opens a window: its taskbar button comes, Ctrl+Alt+F maximizes it, and it shows the home page.
  const openBrowser = async (how, start) => {
    const before = await taskbarInk(page);
    await start();
    await until(async () => await taskbarInk(page) > before + 150, 240, async () => `${how} opened no window: the taskbar's ink ${before}, then ${await taskbarInk(page)}`);
    await page.keyboard.press("Control+Alt+f");
    await until(homePage, 240, async () => `no home page in Ladybird's window, started by ${how}: its colour ${await pageShare(page, demosColour)}`);
  };
  await page.mouse.move(...await at(page, 800, 700));
  const browsing = performance.now();
  await openBrowser("Ctrl+Alt+B", () => page.keyboard.press("Control+Alt+b"));
  const browsed = performance.now();
  await page.screenshot({ path: `${evidence}${browser}-ladybird.png` });
  // An address typed into its bar, and a click on the page's link. Its keys: Ctrl+L takes the bar,
  // Alt+Left and Alt+Right go back and forward, Ctrl+= zooms in and Ctrl+0 back.
  const firstPage = async () => await pageShare(page, [0x20, 0x50, 0xc0]) > 0.3 && await pageShare(page, [0xe0, 0x60, 0x10]) > 0.05;
  const secondPage = async () => await pageShare(page, [0x10, 0xa0, 0x40]) > 0.5;
  await click(page, browserBar);
  await delay(500);
  await page.keyboard.press("Control+a");
  await type(page, `${server.origin}/fixture/desktop/first.html\n`);
  await until(firstPage, 120, () => "Ladybird did not open the typed address");
  await click(page, [browserPage[0] + 300, browserPage[1] + 100]);
  await until(secondPage, 120, () => "Ladybird did not follow the link");
  assert.deepEqual(requests, ["first.html", "second.html"]);
  // The pointer leaves where the link will be again, whose tooltip would cover the page.
  await page.mouse.move(...await at(page, 1200, 700));
  await page.keyboard.press("Alt+ArrowLeft");
  await until(firstPage, 60, () => "Alt+Left did not go back in Ladybird");
  // A zoom key: the page at its new size, and still drawn so 3 s later.
  const link = await pageShare(page, [0xe0, 0x60, 0x10]);
  const zoom = async (key, sized, failure) => {
    await page.keyboard.press(key);
    await until(async () => sized(await pageShare(page, [0xe0, 0x60, 0x10])), 60, failure);
    await delay(3000);
    assert.ok(sized(await pageShare(page, [0xe0, 0x60, 0x10])), `${failure()}, 3 s later`);
  };
  await zoom("Control+Equal", share => share > link * 1.15, () => "Ctrl+= did not zoom Ladybird's page");
  await zoom("Control+Digit0", share => Math.abs(share - link) < link * 0.05, () => "Ctrl+0 did not undo the zoom");
  await page.keyboard.press("Alt+ArrowRight");
  await until(secondPage, 60, () => "Alt+Right did not go forward in Ladybird");
  await page.keyboard.press("Control+l");
  await delay(500);
  await type(page, `${server.origin}/fixture/desktop/first.html\n`);
  await until(firstPage, 120, () => "Ctrl+L did not take Ladybird's bar");
  // Ctrl+Alt+W closes it; the taskbar's Ladybird, the desktop's Ladybird and the menu's Ladybird each start it again, at its home page.
  // (Its window and then its taskbar button go.)
  const closeBrowser = async how => {
    const open = await taskbarInk(page);
    await page.keyboard.press("Control+Alt+w");
    await until(async () => await taskbarInk(page) < open - 150 && !await homePage(), 60, () => `Ctrl+Alt+W did not close Ladybird, started by ${how}`);
  };
  await closeBrowser("Ctrl+Alt+B");
  await openBrowser("the taskbar's Ladybird", () => click(page, ladybirdButton));
  await closeBrowser("the taskbar's Ladybird");
  // The desktop's launchers lie under Ghostty's window: Ctrl+Alt+H minimizes it first, its taskbar button brings it back.
  await page.keyboard.press("Control+Alt+h");
  await delay(1500);
  await openBrowser("the desktop's Ladybird", () => doubleClick(page, ladybirdIcon));
  await closeBrowser("the desktop's Ladybird");
  await openBrowser("the menu's Ladybird", async () => { await page.keyboard.press("Control+Alt+m"); await delay(1200); await click(page, ladybirdItem); });
  await closeBrowser("the menu's Ladybird");
  await click(page, terminalButton);
  await delay(1500);
  // IceWM's Applications menu has its desktop entry too. Ladybird kept ladybird-browser's bookmarks, nine sites,
  // slopshare.dev first.
  await click(page, [300, 300]);
  await delay(1000);
  await shell("icewm-menu-fdo --no-sub-cats | grep -c Ladybird > /tmp/menu-ladybird; ps | awk '$4 == \"ladybird\"' | grep -c . > /tmp/ladybirds; " +
    "awk -F https '{ n -= 1 - NF; s = s $0 } END { print n, (index(s, \"html.spec\") > index(s, \"slopshare\")) }' $HOME/.config/Ladybird/Bookmarks.json > /tmp/bookmarks");

  // Ctrl+Alt+P: amy-gui opens on every package, their names in the text's colour.
  const listing = performance.now();
  await page.keyboard.press("Control+Alt+p");
  // The display's own pixels (this page shows the frame at 0.8, which blurs a screenshot's).
  await until(async () => await near(page, amyTop(), accent, 30) > 400 && await near(page, below, text, 60) > 150, 240,
    () => "amy-gui lists no packages");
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
  await click(page, amy);
  await page.keyboard.press("w");
  await until(async () => await named() === 0, 60, () => "the filter for X11 applications left a library");
  await page.screenshot({ path: `${evidence}${browser}-filtered.png` });
  await page.keyboard.press("w");
  await until(async () => await named() > 20, 60, () => "the list did not come back");
  // The search leaves galculator, the one row; its button installs it (and opens it), and an
  // installed package's name is in the accent.
  await delay(3000);
  // The browser's clipboard is X's (x11-clipboard): the user's paste is the
  // field's Ctrl+V, and the text it asks the selection for is the browser's.
  await copyBesideDolly(page, "galculator");
  await click(page, search);
  await delay(1500);
  await page.keyboard.press("Control+a");
  await page.keyboard.press("Control+v");
  await until(async () => await near(page, below, text, 30) === 0 && await near(page, first, text, 30) > 20, 60, () => "the search did not leave one package");
  await click(page, install);
  await until(async () => await near(page, first, accent, 30) > 20, 480, () => "amy-gui did not install galculator");
  const installed = performance.now();
  // The install opens galculator: its window up (and its focus taken) before the copy below.
  await delay(8000);
  // And X's is the browser's: the field's text, selected and copied there.
  await copyBesideDolly(page, "something else");
  await click(page, search);
  await delay(500);
  await page.keyboard.press("Control+a");
  await page.evaluate(() => { delete document.documentElement.dataset.clipboardCopy; });
  await page.keyboard.press("Control+c");
  await until(() => page.evaluate(() => document.documentElement.dataset.clipboardCopy === "copied"), 20,
    () => "amy-gui's copy did not reach the browser's clipboard");
  assert.equal(await pasteBesideDolly(page), "galculator");
  await page.screenshot({ path: `${evidence}${browser}-installed.png` });

  // The menu holds the application now: Ctrl+Alt+M, Applications (the sixth item: amy's letter is its
  // too), Utility, galculator.
  await page.keyboard.press("Control+Alt+m");
  await delay(1000);
  for (const key of ["ArrowDown", "ArrowDown", "ArrowDown", "ArrowDown", "ArrowDown", "ArrowRight", "u", "g"]) { await page.keyboard.press(key); await delay(1000); }
  await delay(5000);
  // So does the launcher: Ctrl+Alt+R, a part of its name, Enter.
  await page.keyboard.press("Control+Alt+r");
  await delay(2000);
  await type(page, "galc\n");
  await delay(6000);
  await page.screenshot({ path: `${evidence}${browser}-galculator.png` });
  // Ghostty's taskbar button gives it the keyboard back; its shell counts the
  // three galculators (the install's, the menu's, the launcher's) and ends them.
  await click(page, terminalButton);
  await delay(1500);
  await shell("icewm-menu-fdo --no-sub-cats | grep -c -i galculator > /tmp/menu-after; ps | awk '$4 == \"galculator\"' | grep -c . > /tmp/galculators; " +
    "for pid in $(ps | awk '$4 == \"galculator\" { print $1 }'); do kill $pid; done");

  // The taskbar's buttons start the file manager and the editor the image holds.
  // The file manager's menu bar, in the accent, comes where IceWM places its window, right of amy-gui's.
  const menusBefore = await near(page, filesMenus, accent, 30);
  await click(page, [214, 11]);
  await until(async () => await near(page, filesMenus, accent, 30) > menusBefore + 50, 60, () => "no file manager window");
  await click(page, [280, 11]);
  await delay(5000);
  await page.screenshot({ path: `${evidence}${browser}-programs.png` });
  await click(page, terminalButton);
  await delay(1500);
  await shell("ps | awk '$4 == \"mousepad\"' | grep -c . > /tmp/started");
  // Ctrl+Alt+N: the window focused before, the editor's; Ctrl+Alt+W closes it.
  // (The file manager's window is the desktop's process, which stays.)
  await page.keyboard.press("Control+Alt+n");
  await delay(1000);
  await page.keyboard.press("Control+Alt+w");
  await delay(1500);
  // (A click in Ghostty's window: its taskbar button would minimize it, should it have the focus.)
  await click(page, [300, 300]);
  await delay(1500);
  await shell("ps | awk '$4 == \"mousepad\"' | grep -c . > /tmp/closed");

  // amy-gui removes it: its files and its menu entry are gone.
  await click(page, remove);
  await until(async () => await near(page, first, accent, 30) === 0 && await near(page, first, text, 30) > 20, 240, () => "amy-gui did not remove galculator");
  await click(page, terminalButton);
  await delay(1500);
  await shell("test ! -e /usr/bin/galculator && icewm-menu-fdo --no-sub-cats | grep -c -i galculator > /tmp/menu-removed");
  await page.screenshot({ path: `${evidence}${browser}-removed.png` });
  console.log(`desktop ${browser}: taskbar and wallpaper ${((desktop - started) / 1000).toFixed(1)}s after navigation, ` +
    `Ladybird's window ${((windowShown - desktop) / 1000).toFixed(1)}s after them, its page ${((opened - letThrough) / 1000).toFixed(1)}s ` +
    `after it is let through, Ghostty's window ${((ghostty - desktop) / 1000).toFixed(1)}s after Ctrl+Alt+Enter, Ladybird at its home page ` +
    `${((browsed - browsing) / 1000).toFixed(1)}s after Ctrl+Alt+B, amy-gui's list ` +
    `${((listed - listing) / 1000).toFixed(1)}s after Ctrl+Alt+P, galculator installed in ${((installed - listed) / 1000).toFixed(1)}s`);

  await type(page, "kill $(cat /tmp/.X0-pid)\n");
  await prompt(shellPrompt);
  await run("test \"$(cat /tmp/menu-before)\" = 0 && test \"$(cat /tmp/menu-after)\" = 1 && test \"$(cat /tmp/menu-removed)\" = 0");
  await run("test \"$(cat /tmp/galculators)\" = 3");
  await run("test \"$(cat /tmp/started)\" = 1 && test \"$(cat /tmp/closed)\" = 0");
  await run("test \"$(cat /tmp/menu-ladybird)\" = 1 && test \"$(cat /tmp/ladybirds)\" = 0");
  await run("test \"$(cat /tmp/bookmarks)\" = \"9 1\"");
});
