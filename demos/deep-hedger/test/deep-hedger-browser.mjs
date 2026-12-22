// The deep-hedger image starts and computes, in Chrome on a GPU (it is a paused demo: one browser):
// dh-gui loads a chain through the HTTP broker (the service's answer is a fixture here: lognormal
// prices with a band), fits it with dh-fit's kernels on WebGPU and draws the model's bids. Then
// dh-fit's check: the kernels' bids and asks beside the host's own ledger on the same paths, and each
// gradient beside its central difference.
// Usage: DISPLAY=:N node demos/deep-hedger/test/deep-hedger-browser.mjs
import assert from "node:assert/strict";
import { delay, demoTest, framePoint, redirectFetch, shellPrompt, waitForDisplay } from "../../browser.mjs";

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

// The stock's own days: 2,000 closes of a stock whose days are independent, as the chain's Black
// prices take them to be, at a volatility of its own: the fit starts away from the chain's.
const past = 0.2;
function candles() {
  let seed = 7, close = spot;
  const uniform = () => (seed = (seed * 1103515245 + 12345) % 2147483648) / 2147483648;
  const closes = Array.from({ length: 2000 }, () =>
    (close *= Math.exp(past / Math.sqrt(252) * Math.sqrt(-2 * Math.log(uniform() + 1e-12)) * Math.cos(2 * Math.PI * uniform()))).toFixed(4));
  return `{"s":"ok","t":[${closes.map((_, index) => 1500000000 + index * day).join(",")}],"c":[${closes.join(",")}]}`;
}

const requested = [];
await demoTest("deep-hedger", { image: "deep-hedger", webgpu: "window", server: { handle(request, response, path, headers) {
  if (!path.startsWith("/fixture/marketdata/")) return false;
  requested.push(path.replace(/\/$/, ""));
  response.writeHead(200, { ...headers, "content-type": "application/json" });
  response.end(path.includes("/stocks/candles/") ? candles() : chain());
  return true;
} } }, async ({ server, open }) => {
  const { page, prompt, run, text } = await open({ prompt: null, viewport: { width: 1700, height: 1000 },
    setup: page => redirectFetch("https://api.marketdata.app", `${server.origin}/fixture/marketdata`)(page) });
  await page.waitForFunction(() => __dolly.transport.graphicsActive());
  // Waits for pixels of one colour in the frame: dh-gui's labels, the market's bars, the model's bid line.
  const coloured = colour => waitForDisplay(page, ([r, g, b]) => {
    const pixels = displaySnapshot.getContext("2d").getImageData(0, 0, displaySnapshot.width, displaySnapshot.height).data;
    let count = 0;
    for (let index = 0; index < pixels.length; index += 4) count += pixels[index] === r && pixels[index + 1] === g && pixels[index + 2] === b;
    return count > 300;
  }, colour, { timeout: 120_000 }).catch(error => { throw new Error(`no pixels of ${colour}; fetched ${JSON.stringify(requested)}`, { cause: error }); });
  // A press and a release some frames apart, as a hand does: ImGui did not take Playwright's click.
  const click = async (x, y) => {
    await page.mouse.move(...await framePoint(page, x, y));
    await delay(120);
    await page.mouse.down();
    await delay(120);
    await page.mouse.up();
  };
  await coloured([255, 255, 255]);
  await click(476, 18);  // Load quotes
  await coloured([205, 205, 205]);
  // Two requests and no other: the chain, and then the stock's own days.
  for (const deadline = Date.now() + 30_000; requested.length < 2 && Date.now() < deadline;) await delay(100);
  assert.deepEqual(requested, ["/fixture/marketdata/v1/options/chain/AAPL", "/fixture/marketdata/v1/stocks/candles/D/AAPL"]);
  await delay(2000);  // the days are read and their likeliest state found
  await click(844, 18);  // Fit
  await coloured([64, 156, 255]);
  // Ctrl+C: dh-gui and its dh-fit end, and the shell is in front.
  await page.keyboard.press("Control+C");
  await prompt(shellPrompt);
  await run("clear; dh-fit check /tmp/dh/chain.txt 256");
  const checked = await text();
  const pairs = checked.split("DH check generator").map(section =>
    [...section.matchAll(/^DH check \d+ (\S+) (\S+)$/gm)].map(match => [Number(match[1]), Number(match[2])]));
  assert.deepEqual(pairs.map(({ length }) => length), [7, 7], checked);
  for (const section of pairs) {
    const largest = Math.max(...section.map(([, difference]) => Math.abs(difference)));
    for (const [gradient, difference] of section) {
      assert.ok(Math.abs(gradient - difference) <= 0.05 * Math.abs(difference) + 0.01 * largest, `gradient ${gradient}, difference ${difference}`);
    }
  }
  const ledger = [...checked.matchAll(/^DH check \d+ (\S+) (\S+) (\S+) (\S+)$/gm)].map(match => match.slice(1).map(Number));
  assert.equal(ledger.length, 3, checked);
  for (const [bid, ask, hostBid, hostAsk] of ledger) {
    assert.ok(Math.abs(bid - hostBid) < 2e-5 && Math.abs(ask - hostAsk) < 2e-5, `the kernels' ${bid} and ${ask}, the host's ${hostBid} and ${hostAsk}`);
  }
});
