// What the landing's tests share: cher's frame read as the display painted it, a shell of the test's
// own in the session, and home's tiles.
import { statSync } from "node:fs";
import { readFile } from "node:fs/promises";
import { siteContentSecurityPolicy } from "../../../scripts/serve.mjs";
import { delay, pageState } from "../../browser.mjs";

const projectDir = new URL("../../..", import.meta.url).pathname;

// Chrome with no adapter, as on a computer without a graphics card. One in software loses its device, after which
// the front page starts the image again (site/front.mjs), but the image alone does not.
export const noCard = { chromium: ["--disable-software-rasterizer"] };

// A test's server with slopshare.dev's front page at its root, under the site's own policy; while GONE() the
// image's page does not come.
export function frontServer(gone = () => false) {
  const domain = new URL("../../../sites/slopshare.dev/", import.meta.url);
  return { responseHeaders: { "content-security-policy": siteContentSecurityPolicy }, async handle(request, response, path, headers) {
    if (gone() && path === "/landing") return response.writeHead(404, headers).end(), true;
    const picture = /^\/front\/[\w-]+\.webp$/.test(path);
    if (path !== "" && !picture) return false;
    response.writeHead(200, { ...headers, "content-type": picture ? "image/webp" : "text/html; charset=utf-8" })
      .end(await readFile(new URL(picture ? path.slice(1) : "index.html", domain)));
    return true;
  } };
}

export const accent = [0xf2, 0xd4, 0x5c];
export const seconds = milliseconds => (milliseconds / 1000).toFixed(1);
export const mebibytes = bytes => (bytes / 1024 / 1024).toFixed(1);

// The share of a box of cher's frame (its own pixels) that is near a colour, read from the frame the
// display last painted (__dolly.frame()). Not a screenshot: taken many times while waiting, Playwright's
// held the installed Firefox's page still for ten seconds at a time.
export const share = (page, box, [red, green, blue]) => page.evaluate(async ([box, red, green, blue]) => {
  const image = await __dolly.frame();
  if (!image) return 0;
  let near = 0;
  for (let y = box.y; y < box.y + box.height; y++) {
    for (let x = box.x; x < box.x + box.width; x++) {
      const at = (y * image.width + x) * 4;
      if (Math.abs(image.data[at] - red) < 24 && Math.abs(image.data[at + 1] - green) < 24 && Math.abs(image.data[at + 2] - blue) < 24) near++;
    }
  }
  return near / (box.width * box.height);
}, [box, red, green, blue]);

// The share of the page's box (CSS pixels) that is light, read from one screenshot.
export async function lightShare(page, clip) {
  const png = (await page.screenshot({ clip })).toString("base64");
  return page.evaluate(async png => {
    // From its bytes: the site's policy lets no page load a data: address.
    const image = await createImageBitmap(new Blob([Uint8Array.from(atob(png), byte => byte.charCodeAt(0))]));
    const context = Object.assign(document.createElement("canvas"), { width: image.width, height: image.height })
      .getContext("2d", { willReadFrequently: true });
    context.drawImage(image, 0, 0);
    const { data } = context.getImageData(0, 0, image.width, image.height);
    let light = 0;
    for (let i = 0; i < data.length; i += 4) if (data[i] > 200 && data[i + 1] > 200 && data[i + 2] > 200) light++;
    return light / (data.length / 4);
  }, png);
}

// What the page and its Workers have fetched from the test's server: the sizes of the files it
// sent, as often as it sent them, and those of the packs among them.
export function fetched(server) {
  let all = 0, packs = 0;
  for (const [path, count] of server.requests) {
    let size = 0;
    try {
      const file = statSync(projectDir + decodeURIComponent(path));
      size = (file.isDirectory() ? statSync(`${projectDir}${decodeURIComponent(path)}/index.html`) : file).size;
    } catch { continue; }
    all += size * count;
    if (path.startsWith("/dist/packs/")) packs += size * count;
  }
  return { all, packs };
}

export async function until(what, check, timeout = 60_000) {
  for (const deadline = Date.now() + timeout; ;) {
    const value = await check();
    if (value) return value;
    if (Date.now() > deadline) throw new Error(`never: ${what}`);
    await delay(50);
  }
}

// The box in which the page shows cher's frame (the display's canvas), its CSS pixels per frame
// pixel, and the frame's own size.
export const frameBox = page => page.evaluate(() => {
  const canvas = document.querySelector("#display"), bounds = canvas.getBoundingClientRect();
  const { width, height } = canvas, scale = Math.min(bounds.width / width, bounds.height / height);
  return { x: bounds.left + (bounds.width - width * scale) / 2, y: bounds.top + (bounds.height - height * scale) / 2,
    width: width * scale, height: height * scale, scale, frame: { width, height } };
});

// The first frame of cher's on the page.
export const firstFrame = page => page.waitForFunction(() => __dolly.transport.graphicsActive() &&
  Number(document.documentElement.dataset.frameSequence) > 0, undefined, { timeout: 120_000, polling: 20 });

// A command by the shell on a console of the page's (console@0), once the session has enabled it.
export const shell = (page, script) => page.evaluate(async script => {
  const handle = await __dolly.openConsole({ pipes: true, argv: ["/bin/slop", "-c", script] });
  const read = async stream => {
    const reader = stream.getReader(), decoder = new TextDecoder();
    let text = "";
    for (let chunk; !(chunk = await reader.read()).done;) text += decoder.decode(chunk.value, { stream: true });
    return text;
  };
  const output = read(handle.output), errors = read(handle.errors);
  await handle.endInput();
  return { output: await output, errors: await errors, status: await handle.exited };
}, script);

// Home's tiles as /tmp/landing/home lists them, by name: each one's state, its box in the frame and,
// where it failed, why.
export const parseTiles = text => Object.fromEntries(text.trim().split("\n").map(line => {
  const [described, why = ""] = line.split("\t");
  const [state, x, y, width, height, ...name] = described.split(" ");
  return [name.join(" "), { state, x: Number(x), y: Number(y), width: Number(width), height: Number(height), why }];
}));
export const tiles = async page => parseTiles((await shell(page, "cat /tmp/landing/home")).output);

// The landing, opened and measured to its first frame and to home (the bar's lit tab and home's
// title, in the accent); then the Terminal tile by its key, where the session gives itself a
// console, as a visitor could type: the test's own shell from there on; and home again.
// The bytes count from fetchedBefore, what the test's server had sent before (one server serves both
// browsers). Resolves to the frame's box on the page, the box of home's tab in the frame, and what was measured.
export async function arrive(page, started, server, fetchedBefore = 0) {
  const measured = { "ENTRY started (s)": seconds(Date.now() - started) };
  await firstFrame(page);
  measured["first frame (s)"] = seconds(Date.now() - started);
  measured["first frame (MiB)"] = mebibytes(fetched(server).all - fetchedBefore);
  const box = await frameBox(page);
  // The top left corner, where they are, whatever the screen's width.
  const top = { x: 0, y: 0, width: Math.min(box.frame.width, Math.round(400 / box.scale)), height: Math.min(box.frame.height, Math.round(120 / box.scale)) };
  const homeTab = { x: 2, y: 2, width: 12, height: 8 }, tabs = { ...top, y: 2, height: 8 };
  // The bar's lit tab is the focused window's, as cher has it.
  await until("home's title and its lit tab", async () => await share(page, top, accent) > 0.01 && await share(page, homeTab, accent) > 0.7);
  measured["home shown (s)"] = seconds(Date.now() - started);
  measured["home shown (MiB)"] = mebibytes(fetched(server).all - fetchedBefore);
  const asked = Date.now();
  // The first tile, selected at the start, is the Terminal; Enter opens it.
  await page.keyboard.press("Enter");
  await until("the terminal's tab lit, not home's", async () => await share(page, homeTab, accent) < 0.1 && await share(page, tabs, accent) > 0.05);
  measured["Terminal opened (s)"] = seconds(Date.now() - asked);
  // Typed again where the first went before the terminal's shell read it (a loaded host).
  for (let tries = 0; ; tries++) {
    await delay(1000);
    await page.keyboard.type("nena enable console\n", { delay: 10 });
    const enabled = await page.waitForFunction(() => typeof __dolly.openConsole === "function", undefined, { timeout: 10_000 }).then(() => true, () => false);
    if (enabled) break;
    console.error(await pageState(page, `the console not enabled, try ${tries + 1}`));
    if (tries === 2) throw new Error("the console was never enabled");
  }
  // The page has the module's side a moment before the Worker has its own: a console asked for
  // in between is never answered, so the first one is asked again until one answers.
  await until("a console that answers", () => Promise.race([shell(page, "true").then(({ status }) => status === 0), delay(2000).then(() => false)]));
  return { box, homeTab, measured };
}

// Where home's window begins in the frame: under cher's bar, which is all there is above it.
async function homeTop(page, box) {
  const windows = (await shell(page, "cat /dev/win/*/ctl")).output.split("\n").map(line => line.split(" "));
  return box.frame.height - Number(windows.find(words => words.slice(6).join(" ") === "home")[2]);
}

// A tile's middle on the page; a tile below the screen is first brought up by a drag, a finger's or
// the mouse's, which scrolls home. The frame's box is read again each time: the page's bar of keys
// comes with a phone's first finger, and the frame is then shorter.
export async function tileAt(page, box, name, drag) {
  for (let tries = 0; tries < 6; tries++) {
    box = await frameBox(page);
    // The page at rest: a drag's glide goes on after the finger lifts, and a press stops it.
    let place = (await tiles(page))[name];
    for (let before; before?.y !== place.y; place = (await tiles(page))[name]) before = place, await delay(100);
    const { x, y, width, height } = place, top = await homeTop(page, box);
    if (y >= 0 && top + y + height <= box.frame.height) return [box.x + (x + width / 2) * box.scale, box.y + (top + y + height / 2) * box.scale];
    const middle = box.x + box.width / 2;
    await drag([middle, box.y + box.height * (y < 0 ? 0.3 : 0.7)], [middle, box.y + box.height * (y < 0 ? 0.7 : 0.3)]);
    await delay(300);
  }
  throw new Error(`${name}'s tile never came onto the screen`);
}

// A tile opened as a visitor would: a finger's tap where `fingers` is a phone's (test/browser.mjs's
// phone()), else the mouse's click; a tile below the screen is first brought up by a drag.
export async function openTile(page, box, name, fingers) {
  const drag = async (from, to) => {
    if (fingers) await fingers.fingers("touchStart", [from]); else { await page.mouse.move(...from); await page.mouse.down(); }
    for (let step = 1; step <= 8; step++) {
      const point = [from[0], from[1] + (to[1] - from[1]) * step / 8];
      if (fingers) await fingers.fingers("touchMove", [point]); else await page.mouse.move(...point);
      await delay(16);
    }
    // Held still before the lift: a drag that stops, which no glide follows.
    await delay(200);
    if (fingers) await fingers.fingers("touchEnd", [to]); else await page.mouse.up();
  };
  const point = await tileAt(page, box, name, drag);
  if (fingers) await fingers.tap(point); else await page.mouse.click(...point);
}

// Home, by the leader's key.
export async function home(page, homeTab) {
  await page.keyboard.press("`");
  await page.keyboard.press("h");
  await until("home shown", async () => await share(page, homeTab, accent) > 0.7);
}
