// The desktop on a real WebGPU adapter (Chrome on Vulkan, or the installed Firefox, docs/gpu.md),
// on the private X display DISPLAY names, for the tests of gpu@0 programs in X windows: the page
// opened and its taskbar up, and what those tests read off the screen and type into it. And what
// every test of the desktop does about Ladybird, which the desktop opens as it starts.
import assert from "node:assert/strict";
import { basename } from "node:path";
import { chromium } from "playwright-core";
import { launchInstalledFirefox, snapshotDisplay } from "../../../test/browser.mjs";
import { startBrowserServer } from "../../../test/browser-server.mjs";
import { DOLLY_VERSION } from "../../../page/version.mjs";

export const evidence = new URL("../../../build/desktop-evidence/", import.meta.url).pathname;
// A failure's screenshot, named for the test and the browser: the GPU stage runs them all, and a
// later failure kept the only screenshot (round 10i: Airtime's close button, none left).
const failed = name => `${evidence}${basename(process.argv[1], "-browser.mjs")}-${name}-failed.png`;
export const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
export const accent = [0xf2, 0xd4, 0x5c], text = [0xe8, 0xe3, 0xd7];
// amy-gui (demos/desktop/amy-gui), its contents from ORIGIN (packages, as ~/.icewm/winoptions puts
// it): its line of "amy" and the search, the strip of switches (the chosen in the accent) and the
// list of packages, their names in the text's colour.
export const packages = { x: 761, y: 143 };
export const amyTop = (origin = packages) => [origin.x, origin.y, 600, 100];
const amyList = (origin = packages) => [origin.x + 12, origin.y + 100, 760, 400];
// The names' colour within 60: a page that shows the frame smaller blurs their edges.
export const amyShown = async (page, origin = packages) =>
  await near(page, amyTop(origin), accent) > 400 && await near(page, amyList(origin), text, 60) > 150;
// A package named in amy-gui's search, which lists it first. A click on "amy" gives amy-gui the focus,
// Escape leaves the search, / takes it again with its text selected; each waits for the frame before it.
export async function amySearch(page, name, origin = packages) {
  await click(page, [origin.x + 24, origin.y + 21]);
  await sleep(500);
  await page.keyboard.press("Escape");
  await sleep(300);
  await page.keyboard.press("Slash");
  await sleep(800);
  await type(page, name);
  await sleep(1500);
}
// Then its row's first button: install (which opens what it brought) or open, a click as a person makes
// it, whose window then takes the focus.
export const amyButton = (origin = packages) => [origin.x + 680, origin.y + 117];
export async function amyPick(page, name) {
  await amySearch(page, name);
  await click(page, amyButton());
}

const shifted = { ">": "Period", "&": "Digit7", "+": "Equal", '"': "Quote", "_": "Minus", "$": "Digit4", "(": "Digit9", ")": "Digit0",
  ":": "Semicolon", "%": "Digit5", "*": "Digit8" };
// A key every 20 ms, so the desktop reads them before the page's 256 records fill: the page drops
// what has no room (data-input-dropped), and a command missing keys failed rounds at random (round
// 10 of 0.1.10: Xonotic's options, the clipboard test's Pi command). A drop while typing is an error.
export async function type(page, characters) {
  const dropped = () => page.evaluate(() => Number(document.documentElement.dataset.inputDropped ?? 0));
  const before = await dropped();
  for (const character of characters) {
    if (shifted[character]) await page.keyboard.press(`Shift+${shifted[character]}`);
    else if (/[A-Z]/.test(character)) await page.keyboard.press(`Shift+Key${character}`);
    else await page.keyboard.press(character === " " ? "Space" : character === "\n" ? "Enter" : character);
    await sleep(20);
  }
  const after = await dropped();
  if (after !== before) throw new Error(`the page dropped ${after - before} input records while typing`);
}
// What the page shows on the display's canvas, as displaySnapshot at the display's size: a
// screenshot, which has gpu@0's frames where the page shows them over the X server's (true
// fullscreen), as the X server's frame alone does not.
async function snapshotShown(page) {
  const clip = await page.evaluate(() => {
    const canvas = document.querySelector("#display"), bounds = canvas.getBoundingClientRect();
    const scale = Math.min(bounds.width / canvas.width, bounds.height / canvas.height);
    return { x: bounds.left + (bounds.width - canvas.width * scale) / 2, y: bounds.top + (bounds.height - canvas.height * scale) / 2,
      width: canvas.width * scale, height: canvas.height * scale };
  });
  const png = (await page.screenshot({ clip })).toString("base64");
  await page.evaluate(async png => {
    const { width, height } = document.querySelector("#display"), image = new Image();
    image.src = `data:image/png;base64,${png}`;
    await image.decode();
    const canvas = globalThis.displaySnapshot = Object.assign(document.createElement("canvas"), { width, height });
    canvas.getContext("2d", { willReadFrequently: true }).drawImage(image, 0, 0, width, height);
  }, png);
}
// Whether the page shows gpu@0's box over the display (true fullscreen). The installed Firefox draws a
// WebGPU canvas black in a screenshot: it presents without reading back, which Xvfb, a display without
// a GPU, does not show; with dom.webgpu.allow-present-without-readback false it does (3 December, Firefox 159).
export const gpuBoxShown = page => page.evaluate(() => !document.querySelector("#gpu-display").parentElement.hidden);
// How many pixels of the box are within the tolerance of the colour.
export const near = (page, [x, y, w, h], [r, g, b], tolerance = 30) => snapshotShown(page).then(() => page.evaluate(([x, y, w, h, r, g, b, tolerance]) => {
  const data = displaySnapshot.getContext("2d").getImageData(x, y, w, h).data;
  let count = 0;
  for (let i = 0; i < data.length; i += 4) count += Math.abs(data[i] - r) + Math.abs(data[i + 1] - g) + Math.abs(data[i + 2] - b) < tolerance;
  return count;
}, [x, y, w, h, r, g, b, tolerance]));
// The screen kept, and a box's pixels that differ now with how many colours they have.
export const keep = page => snapshotShown(page).then(() => page.evaluate(() => { window.kept = displaySnapshot.getContext("2d").getImageData(0, 0, 1600, 900).data; }));
export const changed = (page, box = [0, 0, 1600, 900]) => snapshotShown(page).then(() => page.evaluate(([x0, y0, width, height]) => {
  const data = displaySnapshot.getContext("2d").getImageData(0, 0, 1600, 900).data, colours = new Set();
  let pixels = 0;
  for (let y = y0; y < y0 + height; y++) for (let x = x0; x < x0 + width; x++) {
    const i = (y * 1600 + x) * 4;
    if (Math.abs(data[i] - kept[i]) + Math.abs(data[i + 1] - kept[i + 1]) + Math.abs(data[i + 2] - kept[i + 2]) <= 40) continue;
    pixels++;
    colours.add(data[i] << 16 | data[i + 1] << 8 | data[i + 2]);
  }
  return { pixels, colours: colours.size };
}, box));
// The taskbar's buttons' names and its clock, in the accent while it shows.
export const taskbar = async page => await near(page, [58, 3, 280, 16], accent) > 300 && await near(page, [1460, 3, 136, 16], accent) > 100;
export const at = (page, x, y) => page.evaluate(([x, y]) => {
  const canvas = document.querySelector("#display"), bounds = canvas.getBoundingClientRect();
  const scale = Math.min(bounds.width / canvas.width, bounds.height / canvas.height);
  return [bounds.left + (bounds.width - canvas.width * scale) / 2 + (x + 0.5) * scale,
    bounds.top + (bounds.height - canvas.height * scale) / 2 + (y + 0.5) * scale];
}, [x, y]);
// A press as a person makes one: the pointer moved there across the screen, then the button.
export async function click(page, [x, y]) {
  await page.mouse.move(...await at(page, x, y), { steps: 10 });
  await sleep(400);
  await page.mouse.down();
  await sleep(120);
  await page.mouse.up();
}
// The focused window's frame, drawn in the accent: its top border's left end, row and right end (a
// run of at least 400 pixels whose left end goes on down 200 more) and its left border's lowest
// row, or null. Read in displaySnapshot.
const frameIn = page => page.evaluate(([r, g, b]) => {
  const data = displaySnapshot.getContext("2d").getImageData(0, 0, 1600, 900).data;
  const isAccent = (x, y) => { const i = (y * 1600 + x) * 4; return Math.abs(data[i] - r) + Math.abs(data[i + 1] - g) + Math.abs(data[i + 2] - b) < 40; };
  for (let y = 31; y < 700; y++) {
    for (let x = 0; x < 1600; x++) {
      if (!isAccent(x, y)) continue;
      let end = x, down = 0;
      while (end + 1 < 1600 && isAccent(end + 1, y)) end++;
      while (y + down + 1 < 900 && isAccent(x, y + down + 1)) down++;
      if (end - x >= 400 && down >= 200) return [x, y, end, y + down];
      x = end;
    }
  }
  return null;
}, accent);
export const focusedFrame = page => snapshotShown(page).then(() => frameIn(page));
// That frame, its close button on the screen, looked for up to 30 s: a window that has just drawn
// may not be framed and focused yet (Firefox, rounds 019v and 10 of 0.1.10: Xonotic's after its
// fullscreen replay, framed in the screenshot taken just after 10 s of looking).
export async function windowFrame(page, name, what) {
  let top = null;
  for (const started = Date.now(); Date.now() - started < 30_000; await sleep(500)) {
    top = await focusedFrame(page);
    if (top && top[2] !== 1599) return top;
  }
  await page.screenshot({ path: failed(name) });
  throw new Error(top ? `${what}'s window runs past the screen's right edge, its close button with it` : `${what}: no focused window`);
}
// A press in the middle of the window whose frame is given, as a player's into a game.
export const clickIn = (page, [left, top, right]) => click(page, [(left + right) / 2, top + 300]);
// How far a game's view turned once the mouse moved to the point: the sideways shift of the box's
// pixels (every fourth row, every second column) that best matches them as they were before,
// within 400 pixels either way. Looked at every quarter second until two looks agree, five
// seconds at most: on a busy machine the turn is drawn many frames after the motion
// (a single look half a second on saw none: desktop-games in Firefox, 9 December 2026).
export async function turned(page, box, [x, y]) {
  await snapshotShown(page);
  await page.evaluate(() => { window.before = displaySnapshot.getContext("2d").getImageData(0, 0, 1600, 900).data; });
  await page.mouse.move(...await at(page, x, y), { steps: 4 });
  let last = NaN;
  for (let look = 0; look < 20; look++) {
    await sleep(250);
    const shift = await viewShift(page, box);
    if (shift === last) return shift;
    last = shift;
  }
  return last;
}
// The mouse moved right from the point by six pixels at a time until the view answers a motion, at
// most ten times: the first motions under a new pointer lock are not the game's (Firefox reports
// the pointer's jump to its centre as one, and on a busy machine later than the next). Where the
// mouse then is.
export async function answering(page, box, [x, y]) {
  for (let moves = 1; moves <= 10; moves++) if (await turned(page, box, [x + 6 * moves, y]) !== 0) return x + 6 * moves;
  throw new Error("the game's view answered none of ten motions of the captured pointer");
}
async function viewShift(page, [x0, y0, x1, y1]) {
  await snapshotShown(page);
  return page.evaluate(([x0, y0, x1, y1]) => {
    const data = displaySnapshot.getContext("2d").getImageData(0, 0, 1600, 900).data;
    let shift = 0, least = Infinity;
    for (let dx = -400; dx <= 400; dx++) {
      let sum = 0, count = 0;
      for (let y = y0; y < y1; y += 4) for (let x = Math.max(x0, x0 + dx); x < Math.min(x1, x1 + dx); x += 2, count++) {
        const i = (y * 1600 + x) * 4, j = (y * 1600 + x - dx) * 4;
        sum += Math.abs(data[i] - before[j]) + Math.abs(data[i + 1] - before[j + 1]) + Math.abs(data[i + 2] - before[j + 2]);
      }
      if (sum / count < least) [least, shift] = [sum / count, dx];
    }
    return shift;
  }, [x0, y0, x1, y1]);
}
// The pointer taken to the window's close button and pressed there: the window closes (another is
// focused, and the screen is again near what keep() kept).
export async function closeByTitleBar(page, name, top, what) {
  await click(page, [top[2] - 12, top[1] + 10]);
  await until(page, name, async () => {
    const now = await focusedFrame(page);
    return now?.join() !== top.join() && (await changed(page)).pixels < 200_000;
  }, 30, `${what}: the title bar's close button did not close it`).catch(async error => {
    // Which half held (round 10i, Chromium: Airtime's, no screenshot left).
    const now = await focusedFrame(page), { pixels } = await changed(page);
    const pointer = await page.evaluate(() => document.pointerLockElement?.id ?? "free");
    throw new Error(`${error.message}: focused frame ${now} (was ${top}), ${pixels} pixels changed, pointer ${pointer}`);
  });
}
// Each check until it holds, a second apart; past the seconds, a screenshot and the failure.
export async function until(page, name, condition, seconds, failure) {
  for (const started = performance.now(); !await condition(); await sleep(1000)) {
    if (performance.now() - started < seconds * 1000) continue;
    await page.screenshot({ path: failed(name) });
    throw new Error(failure);
  }
}
// Ghostty, opened with its keys, and the page's frames counted (gpu@0's, X windows' too).
export async function ghostty(page, name) {
  await page.mouse.move(...await at(page, 800, 700));
  await page.keyboard.press("Control+Alt+Enter");
  await until(page, name, async () => await near(page, [95, 110, 400, 100], text) > 50, 120, "Ghostty's window");
  await sleep(2000);
}
export const gpuFrames = page => page.evaluate(() => __dolly.gpu.stats?.frames ?? 0);

// Ladybird's home page, which the desktop opens it at as it starts: the demos page of the release
// the image is built for. A test that looks at it serves it as one colour (serveDemosPage, from
// when `served` resolves), whether or not the release is published.
export const demosPage = `https://slopshare.dev/v${DOLLY_VERSION}/agents/`, demosColour = [0x20, 0xb0, 0xa0];
export const serveDemosPage = (page, served = Promise.resolve()) => page.route(demosPage, async route => {
  await served;
  await route.fulfill({ contentType: "text/html", headers: { "access-control-allow-origin": "*" },
    body: '<!DOCTYPE html><body style="margin: 0; background: #20b0a0">' });
});
// Ladybird's window at the desktop's start, once IceWM has framed and focused it (in the X server's
// frame: a phone's view of it may be zoomed): its frame, as focusedFrame gives it.
export const framed = page => snapshotDisplay(page).then(() => frameIn(page));
export async function startBrowser(page, name) {
  let frame = null;
  await until(page, name, async () => frame = await framed(page), 240, "the desktop opened no Ladybird");
  return frame;
}
// That window closed by its title bar's close button, so that a test goes on from the desktop as
// it is without it. PRESS is a click there, or a phone's tap.
export async function closeStartBrowser(page, name, press = point => click(page, point)) {
  const frame = await startBrowser(page, name);
  await press([frame[2] - 12, frame[1] + 10]);
  await until(page, name, async () => await framed(page) === null, 60, "Ladybird's close button did not close it");
}

// A step of the desktop's start, a look a second until CONDITION: how long it took and the longest the
// page's status and boot log stood still meanwhile; past SECONDS, a screenshot and what they showed.
async function booted(page, name, what, condition, seconds) {
  const started = performance.now();
  let shown, changed = started, still = 0;
  for (;;) {
    const now = performance.now();
    const look = await page.evaluate(() => `${document.documentElement.dataset.dollyStatus}\n${document.querySelector("#bootstrap-log")?.textContent ?? ""}`);
    if (look !== shown) [shown, changed] = [look, now];
    still = Math.max(still, now - changed);
    const result = { seconds: Math.round((now - started) / 1000), still: Math.round(still / 1000), shown };
    if (await condition()) return result;
    if (now - started > seconds * 1000) {
      await page.screenshot({ path: failed(name) });
      throw new Error(`${name}: ${what} did not end in ${seconds} s; the page's status and boot log were last changed ` +
        `${Math.round((now - changed) / 1000)} s before, still for ${result.still} s at most; the status and the log's end:\n${shown.slice(-1500)}`);
    }
    await sleep(1000);
  }
}

// The desktop in the browser named, on a real adapter, its taskbar up, for the test (given the page
// and the browser); its WebGPU and page errors collected; the server and browser closed after it.
export async function desktop(name, test) {
  assert.ok(["chromium", "firefox"].includes(name));
  const server = await startBrowserServer(new URL("../../..", import.meta.url).pathname, "desktop");
  const browser = await (name === "firefox" ? launchInstalledFirefox() : chromium.launch({ channel: "chrome", headless: false,
    args: ["--no-sandbox", "--ozone-platform=x11", "--enable-unsafe-webgpu", "--use-angle=vulkan", "--enable-features=Vulkan,VulkanFromANGLE"] }));
  const deadline = setTimeout(() => void browser.close(), 600_000);
  try {
    const page = await browser.newPage({ viewport: { width: 1600, height: 900 } }), errors = [];
    page.setDefaultTimeout(0);
    page.on("pageerror", error => errors.push(error.message));
    page.on("console", message => { if (message.text().startsWith("Dolly GPU:")) errors.push(message.text()); });
    await page.addInitScript(policy => { globalThis.DOLLY_HTTP_POLICY = policy; }, { rules: [] });
    await page.goto(`${server.origin}/desktop/`);
    const status = () => page.evaluate(() => document.documentElement.dataset.dollyStatus);
    const ready = await booted(page, name, "the page's boot", async () => ["ready", "failed"].includes(await status()), 240);
    assert.equal(await status(), "ready", `${name}: the page's boot failed:\n${ready.shown.slice(-1500)}`);
    const graphics = await booted(page, name, "the desktop's display",
      () => page.evaluate(() => globalThis.__dolly?.transport.graphicsActive() && document.querySelector("#display").width === 1600), 120);
    const bar = await booted(page, name, "the desktop's taskbar", () => taskbar(page), 120);
    console.log(`desktop ${name}: ready in ${ready.seconds} s, its status and boot log still for ${ready.still} s at most; ` +
      `its display ${graphics.seconds} s later (still ${graphics.still} s), its taskbar ${bar.seconds} s after that (still ${bar.still} s)`);
    await closeStartBrowser(page, name);
    // A press on the wallpaper, as a user's first: the page's keys are then the desktop's. Without
    // it the first chord was lost now and then (Ctrl+Alt+Enter, Ctrl+Alt+P, in both browsers).
    await click(page, [1000, 450]);
    await test(page, browser);
    assert.deepEqual(errors, [], `${name}: no WebGPU or page errors`);
  } finally {
    clearTimeout(deadline);
    await browser.close();
    await server.close();
  }
}
// The desktop in demoTest's browser, without a GPU: its page (open()'s result) once the taskbar is up and
// Ladybird closed, the keys the desktop's after a press on the wallpaper.
export async function openDesktop(open, name) {
  const session = await open({ prompt: null, viewport: { width: 1600, height: 900 } }), { page } = session;
  await page.waitForFunction(() => globalThis.__dolly?.inputTransport?.leased() && document.querySelector("#display").width === 1600,
    null, { timeout: 120_000, polling: 100 });
  await until(page, name, () => taskbar(page), 120, "the desktop's taskbar");
  await closeStartBrowser(page, name);
  await click(page, [1000, 450]);
  return session;
}
