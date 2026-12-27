// The front page in Dolly on a real graphics card, on the private X display DISPLAY names (Chrome on Vulkan, or the
// installed Firefox): it draws on the card, a turn of the wheel moves it, GridCraft opens in the page's window and
// draws its sheet there, and Back closes it. In Chrome the browser's graphics process is then ended: the page starts
// again without the card.
// Usage: [DOLLY_BROWSER=firefox] node demos/landing/test/landing-gpu-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { frontServer, lightShare, until } from "./landing.mjs";

// Screenshots show gpu@0's canvas in Firefox only without its present without readback (gpu-desktop.mjs).
const launch = { chromium: [], firefox: { "dom.webgpu.allow-present-without-readback": false } };

for (const browser of browsers) await demoTest("the front page on the graphics card", { image: "landing", webgpu: "window", browser,
  launch: launch[browser], server: frontServer(), timeout: 300_000 }, async ({ server, open }) => {
  const { page } = await open({ prompt: null, viewport: { width: 1600, height: 900 } });
  await page.goto(`${server.origin}/`);
  const live = processor => page.waitForFunction(processor => document.documentElement.classList.contains("live") &&
    Boolean(document.querySelector(".computer").dollyFiles) === processor, processor, { timeout: 60_000 });
  await live(false);
  const presents = () => page.evaluate(() => document.querySelector(".computer").contentWindow.__dolly.gpu.stats.presents);
  const before = await presents();
  await page.mouse.move(800, 500);
  await page.mouse.wheel(0, 300);
  await until("the page moved on the card", async () => await presents() > before);
  await page.keyboard.type("gridcraft", { delay: 60 });
  await page.keyboard.press("Enter");
  const opened = page.locator('.dolly-window iframe[src*="gridcraft"]');
  await opened.waitFor({ timeout: 30_000 });
  await until("GridCraft's sheet in the window", async () => await lightShare(page, await opened.boundingBox()) > 0.25, 120_000);
  await page.evaluate(() => history.back());
  await page.waitForFunction(() => document.querySelector(".dolly-window p[role=alert]") || !document.querySelector(".dolly-window"));
  const asked = page.getByRole("button", { name: "Close without saving", exact: true });
  if (await asked.count()) await asked.click();
  await page.waitForFunction(() => !document.querySelector(".dolly-window"));
  assert.ok(await page.evaluate(() => document.documentElement.classList.contains("live")));
  if (browser !== "chromium") return;
  await (await page.context().browser().newBrowserCDPSession()).send("Browser.crashGpuProcess");
  await live(true);
});
