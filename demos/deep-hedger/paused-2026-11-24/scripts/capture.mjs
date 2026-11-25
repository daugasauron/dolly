// A real fit, captured: the served build (9060) in Chrome on the GPU loads AAPL's chain, fits for
// SECONDS, selects the three first picks on the way, and then posts /tmp/dh's chain and the fit's
// whole output from the Dolly shell (curl, through the HTTP broker) to a server here that keeps them.
// Usage: DISPLAY=:N node capture.mjs OUTDIR SECONDS [PATHS]
// REPLAY=CHAIN.json,HISTORY.json answers the service's two requests from those files, so that
// fits on different days see one chain.
import { mkdir, readFile, writeFile } from "node:fs/promises";
import { createServer } from "node:http";
import { chromium } from "/home/daug/dev/dolly/work/dh-ui/node_modules/playwright-core/index.mjs";
import { delay, framePoint, redirectFetch, shellPrompt } from "/home/daug/dev/dolly/work/dh-ui/demos/browser.mjs";

const out = process.argv[2], seconds = Number(process.argv[3] ?? 300), paths = process.argv[4];
await mkdir(out, { recursive: true });
const cors = { "access-control-allow-origin": "*", "access-control-allow-headers": "*", "access-control-allow-methods": "GET, POST, PUT, OPTIONS",
  "cross-origin-resource-policy": "cross-origin" };
const replay = process.env.REPLAY?.split(",");
const keeper = createServer(async (request, response) => {
  if (replay && request.method === "GET")
    return response.writeHead(200, { ...cors, "content-type": "application/json" }).end(await readFile(replay[request.url.includes("/stocks/candles/") ? 1 : 0]));
  const chunks = [];
  request.on("data", chunk => chunks.push(chunk));
  request.on("end", async () => {
    if (request.method !== "OPTIONS") await writeFile(`${out}/${request.url.replace(/[^a-z.]/g, "")}`, Buffer.concat(chunks));
    response.writeHead(200, cors).end("kept\n");
  });
}).listen(9087, "127.0.0.1");
const browser = await chromium.launch({ channel: "chrome", headless: false,
  args: ["--no-sandbox", "--ozone-platform=x11", "--enable-unsafe-webgpu", "--use-angle=vulkan", "--enable-features=Vulkan,VulkanFromANGLE"] });
try {
  const page = await (await browser.newContext({ viewport: { width: 1600, height: 900 } })).newPage();
  if (replay) await redirectFetch("https://api.marketdata.app", "http://127.0.0.1:9087")(page);
  await page.goto(`http://127.0.0.1:${process.env.PORT ?? 9060}/deep-hedger/`);
  await page.waitForFunction(() => ["ready", "failed"].includes(document.documentElement.dataset.dollyStatus), null, { timeout: 180_000 });
  await page.waitForFunction(() => __dolly.transport.graphicsActive());
  const click = async (x, y) => {
    await page.mouse.move(...await framePoint(page, x, y));
    await delay(150);
    await page.mouse.down();
    await delay(120);
    await page.mouse.up();
    await delay(500);
  };
  await delay(3000);
  if (process.env.SYMBOL) {
    await click(40, 18);  // the symbol's field: a replay answers any name, the field names it on screen
    await page.keyboard.press("Control+A");
    await page.keyboard.type(process.env.SYMBOL, { delay: 50 });
    await page.keyboard.press("Tab");
    await delay(500);
  }
  await click(476, 18);  // Load quotes
  await delay(8000);
  if (process.env.COST) {
    await click(571, 18);  // the stock cost's field, in basis points
    await page.keyboard.press("Control+A");
    await page.keyboard.type(process.env.COST, { delay: 50 });
    await page.keyboard.press("Tab");
    await delay(500);
    await page.screenshot({ path: `${out}/cost.png` });
  }
  if (paths) {
    await click(748, 18);  // the paths' field
    await page.keyboard.press("Control+A");
    await page.keyboard.type(paths, { delay: 50 });
    await page.keyboard.press("Tab");
    await delay(500);
    await page.screenshot({ path: `${out}/paths.png` });
  }
  await click(844, 18);  // Fit
  if (process.env.START_OVER) await delay(3000), await click(1004, 18);  // another fit: other random paths
  await delay(60_000);
  await click(125, 92);  // Picks: its three first rows
  for (const y of [190, 207, 224]) await click(400, y);
  await delay(1000 * seconds - 60_000);
  await page.screenshot({ path: `${out}/picks.png` });
  await page.keyboard.press("Control+C");
  await page.waitForFunction(() => !__dolly.transport.graphicsActive(), null, { timeout: 30_000 });
  await page.evaluate(([source, flags]) => __dolly.waitForInteractiveTerminal(new RegExp(source, flags), "terminal prompt", 0), [shellPrompt.source, shellPrompt.flags]);
  for (const file of ["chain.json", "chain.txt", "chain.txt.shown", "fit.out"]) {
    const status = await page.evaluate(command => __dolly.submit(command), `curl -s -m 300 -X POST --data-binary @/tmp/dh/${file} http://127.0.0.1:9087/${file}`);
    console.log(file, status, (await page.evaluate(() => __dolly.visibleTerminalText())).trim().split("\n").at(-2));
  }
} finally {
  await browser.close();
  keeper.close();
}
