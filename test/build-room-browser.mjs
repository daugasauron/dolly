// A build where the browser has little room left for this site (Firefox's limit, made small): the images it reads
// and the one it makes are then held in memory, and the image starts.
// Usage: node test/build-room-browser.mjs firefox
import assert from "node:assert/strict";
import { browserTest } from "./browser.mjs";

// In KiB for all sites; one site has a fifth, here 40 MB.
await browserTest("a build with little room", { image: "system-tools", browsers: ["firefox"], timeout: 300_000,
  launch: { firefox: { "dom.quotaManager.temporaryStorage.fixedLimit": 200_000 } } }, async ({ browser, server }) => {
  const page = await browser.newPage();
  await page.goto(`${server.origin}/custom/`);
  const { quota } = await page.evaluate(() => navigator.storage.estimate());
  assert.ok(quota < 50e6, `the browser's limit is ${quota}`);
  await page.getByRole("button", { name: /Build and run/ }).click();
  await page.waitForFunction(() => ["ready", "failed"].includes(document.documentElement.dataset.dollyStatus), null, { timeout: 200_000 });
  assert.equal(await page.evaluate(() => document.documentElement.dataset.dollyStatus), "ready");
});
