// Every program that the front page names by address (./program/#NAME) opens there alone: in the terminal it says what it should, on
// the page it has the display with a picture on it, and neither cher nor an X server is fetched. Prints for each NAME, the seconds and
// whether it came; leaves a picture of each in build/evidence.
// It needs a site served somewhere, packed or a checkout with its pages, and a GPU window on DISPLAY.
// Usage: node demos/program/test/program-browser.mjs SITE [NAME...], SITE such as http://127.0.0.1:8080/ (DOLLY_BROWSER=firefox)
import { mkdir, readFile } from "node:fs/promises";
import { chromium } from "playwright-core";
import { delay, gpuWindow } from "../../browser.mjs";
import { launchInstalledFirefox } from "../../../test/browser.mjs";

const [site, ...asked] = process.argv.slice(2);
if (!site) {
  console.log("skipped: needs the address of a site");
  process.exit(77);
}
const front = await readFile(new URL("../../../sites/slopshare.dev/index.html", import.meta.url), "utf8");
const listed = [...front.matchAll(/href="\.\/program\/#([a-z0-9-]+)"/g)].map(([, name]) => name);
const names = asked.length ? asked : listed;
// What a program of the terminal shows once it is there; a language without a prompt of its own has the shell's, below a line on how to begin.
const says = { python: /^>>>/m, ocaml: /^#/m, nvim: /NVIM v/, tmux: /^\[\S*\] 0:/m, "emacs-gtk": /GNU Emacs/,
  ...Object.fromEntries(["go", "mojo", "rust", "zig-llvm", "lean"].map(name => [name, /^\S+ .*\.\n[\s\S]*dolly:\S*\$ *$/m])) };
const unwanted = /\/dolly-(?:cher|cher-session|xorg-server|xdotool|bar)-system-snapshot/, longest = 240_000;
const evidence = new URL("../../../build/evidence/", import.meta.url).pathname;
await mkdir(evidence, { recursive: true });
const fox = process.env.DOLLY_BROWSER === "firefox";
const browser = fox ? await launchInstalledFirefox()
  : await chromium.launch({ channel: "chrome", headless: false, args: ["--no-sandbox", "--mute-audio", ...gpuWindow] });

// How many pixels of the page are neither black nor the terminal's ground.
async function drawn(page) {
  const png = (await page.screenshot()).toString("base64");
  return page.evaluate(async png => {
    const image = await createImageBitmap(new Blob([Uint8Array.from(atob(png), letter => letter.charCodeAt(0))]));
    const context = new OffscreenCanvas(image.width, image.height).getContext("2d");
    context.drawImage(image, 0, 0);
    const { data } = context.getImageData(0, 0, image.width, image.height);
    let count = 0;
    for (let at = 0; at < data.length; at += 4) if (Math.max(data[at], data[at + 1], data[at + 2]) > 0x30) count++;
    return count;
  }, png);
}

const lost = [];
for (const name of names) {
  const context = await browser.newContext({ viewport: { width: 1280, height: 800 }, serviceWorkers: "block" }), page = await context.newPage();
  const fetched = [], started = Date.now();
  context.on("request", request => fetched.push(new URL(request.url()).pathname));
  let came = false, why = "";
  try {
    await page.goto(new URL(`program/#${name}`, site).href);
    await page.waitForFunction(() => ["ready", "failed"].includes(document.documentElement.dataset.dollyStatus), null, { timeout: 60_000 });
    while (!came && Date.now() - started < longest) {
      const onPage = await page.evaluate(() => __dolly.transport.graphicsActive());
      // A program may take the page while the terminal is read.
      const text = onPage ? "" : await page.evaluate(() => __dolly.visibleTerminalText()).catch(() => "");
      if (/could not be fetched/.test(text)) break;
      came = says[name] ? !onPage && says[name].test(text)
        : onPage && await drawn(page) > 8000; // More than the line that says it starts, which stands until its first picture.
      if (!came) await delay(100);
    }
  } catch (error) { why = String(error); }
  const seconds = ((Date.now() - started) / 1000).toFixed(1);
  const extra = [...new Set(fetched.filter(path => unwanted.test(path)))];
  // The terminal's text was read by selecting it: a click with Shift lets go.
  if (says[name]) {
    await page.keyboard.down("Shift");
    await page.mouse.click(20, 20);
    await page.keyboard.up("Shift");
  }
  await delay(1500);
  await page.screenshot({ path: `${evidence}program-${fox ? "firefox" : "chromium"}-${name}.png` }).catch(() => {});
  console.log(`${name}\t${seconds}\t${came ? extra.length ? `fetched ${extra.join(" ")}` : "came" : "DID NOT COME"}`);
  if (!came || extra.length) {
    lost.push(name);
    console.log(why, await page.evaluate(() => __dolly.visibleTerminalText()).catch(String));
  }
  await context.close();
}
await browser.close();
if (lost.length) throw new Error(`not as they should be: ${lost.join(" ")}`);
console.log(`${names.length} programs came alone by their address`);
