import { chromium } from "/home/daug/dev/dolly/work/dh-ui/node_modules/playwright-core/index.mjs";
const browser = await chromium.launch({ channel: "chrome", headless: true, args: ["--no-sandbox", "--enable-unsafe-webgpu"] });
const page = await browser.newPage();
page.on("console", m => console.log("console:", m.text().slice(0, 300)));
await page.goto(process.argv[2]);
await page.waitForFunction(() => ["ready", "failed"].includes(document.documentElement.dataset.dollyStatus), null, { timeout: 120_000 }).catch(e => console.log("no status"));
console.log(await page.evaluate(() => document.documentElement.dataset.dollyStatus), (await page.locator("#bootstrap-log").textContent().catch(() => "")).slice(-600));
await browser.close();
