// Every program that a site's front page names by address (./program/#NAME) opens in cher too, at ./cher/#NAME, from the site's own packages:
// its window is on the workspace that is shown, has the keys and more in it than a terminal's cursor, or it has the page. Prints a line for each, NAME, seconds
// and whether it came; leaves a picture of each in build/evidence. Says for one that did not come what enya and the X server wrote.
// It needs a site served somewhere, packed or a checkout with its pages, and a GPU window on DISPLAY.
// Usage: node demos/cher/test/addresses-browser.mjs SITE [NAME...], SITE such as http://127.0.0.1:8080/v0.1.12/
import { mkdir } from "node:fs/promises";
import { chromium } from "playwright-core";
import { delay, gpuWindow } from "../../browser.mjs";
import { shell } from "../../landing/test/landing.mjs";
import { launchInstalledFirefox } from "../../../test/browser.mjs";

const [site, ...asked] = process.argv.slice(2);
if (!site) {
  console.log("skipped: needs the address of a site");
  process.exit(77);
}
const listed = [...new Set([...(await (await fetch(site)).text()).matchAll(/href="\.\/program\/#([a-z0-9-]+)"/g)].map(match => match[1]))];
const names = asked.length ? asked : listed;
for (const name of names) if (!listed.includes(name)) throw new Error(`the front page has no ./program/#${name}`);
if (!names.length) throw new Error("the front page names no program");
const evidence = new URL("../../../build/evidence/", import.meta.url).pathname, longest = 150_000;
await mkdir(evidence, { recursive: true });
const browser = process.env.DOLLY_BROWSER === "firefox" ? await launchInstalledFirefox()
  : await chromium.launch({ channel: "chrome", headless: false, args: ["--no-sandbox", "--mute-audio", ...gpuWindow] });

// A console for the test's shell, which only the session can switch on: the page hands in a file more, first in the PATH of
// cher's session, that does so on its way to the bar.
const bar = "#!/bin/slop\nnena enable console > /dev/null 2>&1\nexec /usr/bin/bar \"$@\"\n", named = '{ "/tmp/opened-with": named }';
async function withConsole(page) {
  await page.route("**/site/route.mjs", async route => {
    const response = await route.fetch(), text = await response.text();
    if (!text.includes(named)) throw new Error("site/route.mjs no longer hands in the address's name as this test knows it");
    await route.fulfill({ response, body: text.replace(named, () => `{ "/tmp/opened-with": named, "/usr/share/cher/bin/bar": ${JSON.stringify(bar)} }`) });
  });
}

// Whether NAME is there: enya no longer waits for it and the window with the keys is a program's, on the shown workspace,
// not the terminal that enya opens where a program failed; or, for one that takes the page, it runs and the frame is its own.
const look = name => `test ! -e /tmp/enya/${name}.failed && test ! -e /tmp/enya/.shell-${name} || echo failed
grep '^${name}|' /usr/share/cher/apps | cut -d '|' -f 4
test -e /tmp/enya/${name} && echo waits
cat /tmp/cher/state /proc/processes`;
// What the page shows below cher's bar: how many colours, and how many pixels that are neither black nor cher's ground (#262626).
async function picture(page) {
  const png = (await page.screenshot()).toString("base64");
  return page.evaluate(async png => {
    const image = await createImageBitmap(new Blob([Uint8Array.from(atob(png), letter => letter.charCodeAt(0))]));
    const context = new OffscreenCanvas(image.width, image.height).getContext("2d"), colours = new Set();
    context.drawImage(image, 0, 0);
    const { data } = context.getImageData(0, 40, image.width, image.height - 40);
    let drawn = 0;
    for (let at = 0; at < data.length; at += 4) {
      const colour = data[at] << 16 | data[at + 1] << 8 | data[at + 2];
      colours.add(colour);
      if (colour !== 0 && colour !== 0x262626) drawn++;
    }
    return { colours: colours.size, drawn };
  }, png);
}
async function came(page, name) {
  const { output } = await shell(page, look(name));
  if (/^failed$/m.test(output)) return "failed";
  if (/^page$/m.test(output)) {
    // Its own picture, not the dark before it.
    return new RegExp(` (?:running|waiting) (?:\\S*/)?${name}(?: |$)`, "m").test(output) && (await picture(page)).colours > 1000;
  }
  const shown = output.match(/^shown (\d+)$/m)?.[1];
  // A terminal's cursor is some 200 pixels.
  return !/^waits$/m.test(output) && new RegExp(`^window \\d+ ${shown} \\S*focused`, "m").test(output) &&
    !/^window \d+ \d+ \S*(?:focused\S*blank|blank\S*focused)/m.test(output) && (await picture(page)).drawn > 600;
}

const lost = [];
for (const name of names) {
  const page = await (await browser.newContext({ viewport: { width: 1600, height: 900 }, serviceWorkers: "block" })).newPage(), started = Date.now();
  let state = false, why = "";
  try {
    await withConsole(page);
    await page.goto(new URL(`cher/#${name}`, site).href);
    await page.waitForFunction(() => document.documentElement.dataset.dollyStatus === "failed" || typeof globalThis.__dolly?.openConsole === "function", null, { timeout: 60_000 });
    while (!state && Date.now() - started < longest) {
      // A console asked for before the Worker has its side is never answered.
      state = await Promise.race([came(page, name), delay(10_000).then(() => false)]);
      if (!state) await delay(300);
    }
  } catch (error) { why = String(error); }
  const seconds = ((Date.now() - started) / 1000).toFixed(1);
  await delay(1000);
  await page.screenshot({ path: `${evidence}address-${name}.png` }).catch(() => {});
  console.log(`${name}\t${seconds}\t${state === true ? "came" : "DID NOT COME"}`);
  if (state !== true) {
    lost.push(name);
    const said = await Promise.race([shell(page, `cat /tmp/cher/state; tail -n 20 /tmp/enya/${name}* /tmp/enya/.out-${name} /tmp/cher/x*.log; cat /proc/processes`), delay(10_000)]).catch(error => ({ output: String(error) }));
    console.log(why, said?.output ?? "the console says nothing");
  }
  await page.context().close();
}
await browser.close();
if (lost.length) throw new Error(`did not come: ${lost.join(" ")}`);
console.log(`${names.length} programs came by their address`);
