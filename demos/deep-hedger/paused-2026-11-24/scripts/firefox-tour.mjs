// The served build (9060) in the installed Firefox with WebGPU: every tab, a sort, a selection, Pause.
// Usage: DISPLAY=:N node firefox-tour.mjs OUTDIR
import { mkdir } from "node:fs/promises";
import { firefox } from "/home/daug/dev/dolly/work/dh-ui/node_modules/playwright-core/index.mjs";
import { delay, framePoint } from "/home/daug/dev/dolly/work/dh-ui/demos/browser.mjs";

const out = process.argv[2];
await mkdir(out, { recursive: true });
// The installed Firefox is a snap with a private /tmp: its profile must live under $HOME.
process.env.TMPDIR = `${out}/tmp`;
await mkdir(process.env.TMPDIR, { recursive: true });
const browser = await firefox.launch({ channel: "moz-firefox", headless: false, firefoxUserPrefs: { "dom.webgpu.enabled": true } });
try {
  const page = await (await browser.newContext({ viewport: { width: 1600, height: 900 } })).newPage();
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
  const move = async (x, y) => { await page.mouse.move(...await framePoint(page, x, y)); await delay(600); };
  const shot = name => page.screenshot({ path: `${out}/${name}.png` });
  await delay(3000);
  await click(476, 18);  // Load quotes
  await delay(8000);
  await click(844, 18);  // Fit
  await delay(70_000);
  await move(300, 420), await shot("chain");
  await click(77, 92), await click(1420, 174), await click(1420, 174), await shot("table-sorted");
  await click(125, 92), await click(25, 112), await shot("picks-more"), await click(25, 112);
  await click(400, 160);
  await click(851, 18);  // Pause
  await delay(12_000);
  await click(400, 177);
  await delay(3000);
  await click(172, 92), await move(300, 300), await shot("hedge-paused");
  await click(221, 92), await shot("stock");
  await click(262, 92), await shot("fit");
  await click(318, 92), await shot("internals-spreads");
  await click(97, 115), await shot("internals-network");
  console.log(`firefox ${browser.version()} on ${await page.evaluate(() => __dolly.gpu.adapter)}`);
} finally {
  await browser.close();
}
