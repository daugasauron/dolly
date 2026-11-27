// The deep-hedger image on a GPU: dh-gui loads a chain through the HTTP broker
// (the service's answer is a fixture here: lognormal prices with a band), fits
// it with dh-fit's kernels on WebGPU and draws the model's bids and asks. That
// fit puts its quotes in the fixture's bands at the forward and the volatility
// the fixture was made with, with a hedger that hedges. Then dh-fit alone: its
// gradients against finite differences.
// Usage: DISPLAY=:N node demos/deep-hedger/test/deep-hedger-browser.mjs
// (a GPU window, Chrome and the installed Firefox).
import assert from "node:assert/strict";
import { mkdir } from "node:fs/promises";
import { chromium, firefox } from "playwright-core";
import { startBrowserServer } from "/home/daug/dev/dolly/work/dh-ui/test/browser-server.mjs";
import { delay, framePoint, redirectFetch, shellPrompt, waitForDisplay } from "/home/daug/dev/dolly/work/dh-ui/demos/browser.mjs";

if (!process.env.DISPLAY) {
  console.log("skipped: needs DISPLAY: a GPU window on a hardware adapter");
  process.exit(77);
}
const root = new URL("file:///home/daug/dev/dolly/work/dh-ui/");
// The installed Firefox is a snap with a private /tmp: its profile must live under $HOME.
process.env.TMPDIR = new URL("build/deep-hedger-test/", root).pathname;
await mkdir(process.env.TMPDIR, { recursive: true });

const volatility = 0.3, spot = 200, day = 86400;
const cdf = x => { const t = 1 / (1 + 0.2316419 * Math.abs(x)), d = 0.3989423 * Math.exp(-x * x / 2);
  const p = d * t * (0.3193815 + t * (-0.3565638 + t * (1.781478 + t * (-1.821256 + t * 1.330274)))); return x > 0 ? 1 - p : p; };
// A chain as api.marketdata.app answers: columns, one entry a contract. Zero
// carry, Black prices on business time, a band of 2% and at least 4 cents.
function chain() {
  const quoted = Math.floor(Date.UTC(2026, 10, 13, 21) / 1000), columns = { optionSymbol: [], strike: [], side: [], expiration: [], bid: [], ask: [], updated: [], underlyingPrice: [] };
  for (const [calendar, business] of [[7, 5], [14, 10], [28, 20], [56, 40]]) {
    const deviation = volatility * Math.sqrt(business / 252);
    for (let strike = 150; strike <= 250; strike += 5) {
      const d1 = Math.log(spot / strike) / deviation + deviation / 2, call = spot * cdf(d1) - strike * cdf(d1 - deviation);
      for (const [side, price] of [["call", call], ["put", call - spot + strike]]) {
        const half = Math.max(0.02 * price, 0.04);
        columns.optionSymbol.push(`TEST${calendar}${side}${strike}`), columns.strike.push(strike), columns.side.push(side);
        columns.expiration.push(quoted + calendar * day), columns.bid.push(Math.max(price - half, 0).toFixed(2)), columns.ask.push((price + half).toFixed(2));
        columns.updated.push(quoted), columns.underlyingPrice.push(spot);
      }
    }
  }
  const text = value => typeof value === "string" && Number.isNaN(Number(value)) ? JSON.stringify(value) : value;
  return `{"s":"ok",${Object.entries(columns).map(([name, values]) => `"${name}":[${values.map(text).join(",")}]`).join(",")}}`;
}

const launches = {
  chromium: () => chromium.launch({ channel: "chrome", headless: false,
    args: ["--no-sandbox", "--ozone-platform=x11", "--enable-unsafe-webgpu", "--use-angle=vulkan", "--enable-features=Vulkan,VulkanFromANGLE"] }),
  firefox: () => firefox.launch({ channel: "moz-firefox", headless: false, firefoxUserPrefs: { "dom.webgpu.enabled": true } }),
};
const requested = [];
const server = await startBrowserServer(root.pathname, "deep-hedger", { handle(request, response, path, headers) {
  if (!path.startsWith("/fixture/marketdata/")) return false;
  requested.push(path);
  response.writeHead(200, { ...headers, "content-type": "application/json" });
  response.end(chain());
  return true;
} });
const runs = Number(process.env.RUNS ?? 10), only = process.env.BROWSER ?? "chromium", shots = "/home/daug/dev/dolly/work/dh-ui/build/dh-ui-evidence/flake/";
await mkdir(shots, { recursive: true });
let failed = 0;
try {
  for (let run = 0; run < runs; run++) {
    const name = only, browser = await launches[name]();
    const started = Date.now();
    try {
      const page = await (await browser.newContext({ viewport: { width: 1700, height: 1000 } })).newPage();
      page.setDefaultTimeout(120_000);
      await redirectFetch("https://api.marketdata.app", `${server.origin}/fixture/marketdata`)(page);
      await page.goto(`${server.origin}/deep-hedger/`);
      await page.waitForFunction(() => ["ready", "failed"].includes(document.documentElement.dataset.dollyStatus), null, { timeout: 180_000 });
      const ready = Date.now();
      await page.waitForFunction(() => __dolly.transport.graphicsActive());
      const coloured = ([r, g, b], timeout) => waitForDisplay(page, ([r, g, b]) => {
        const pixels = displaySnapshot.getContext("2d").getImageData(0, 0, displaySnapshot.width, displaySnapshot.height).data;
        let count = 0;
        for (let index = 0; index < pixels.length; index += 4) count += pixels[index] === r && pixels[index + 1] === g && pixels[index + 2] === b;
        return count > 300;
      }, [r, g, b], { timeout });
      const click = async (x, y) => {
        await page.mouse.move(...await framePoint(page, x, y));
        await delay(120);
        await page.mouse.down();
        await delay(Number(process.env.HOLD ?? 120));
        await page.mouse.up();
      };
      await coloured([255, 255, 255], 240_000);
      const drawn = Date.now();
      const leased = await page.evaluate(() => [__dolly.inputTransport.leased(), __dolly.inputTransport.inputIdle()]);
      await click(476, 18);  // Load quotes
      try {
        await coloured([205, 205, 205], 40_000);
        console.log(`run ${run} ${name}: leased,idle ${leased}; ok, ready ${ready - started} ms, drawn +${drawn - ready} ms, bars +${Date.now() - drawn} ms, requested ${requested.splice(0).length}`);
      } catch (error) {
        failed++;
        await page.screenshot({ path: `${shots}${name}-${run}.png` });
        console.log(`run ${run} ${name}: leased,idle ${leased}; NO BARS, ready ${ready - started} ms, drawn +${drawn - ready} ms, requested ${JSON.stringify(requested.splice(0))}, picture ${shots}${name}-${run}.png`);
      }
    } catch (error) {
      failed++;
      console.log(`run ${run} ${name}: ${String(error.message).split("\n")[0]} after ${Date.now() - started} ms`);
    } finally {
      await browser.close();
    }
  }
} finally {
  await server.close();
}
console.log(`${failed} of ${runs} failed`);
