// A save in a private window goes with the window: the page says so where the browser tells (Chrome), and
// never in an ordinary window, whose profile is on disk.
import assert from "node:assert/strict";
import { mkdtemp, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { chromium, firefox } from "playwright-core";
import { browserTest } from "./browser.mjs";

await browserTest("session private", { image: "system", timeout: 240_000 }, async ({ name, browser, server }) => {
  const profile = await mkdtemp(join(tmpdir(), "dolly-ordinary-"));
  const ordinary = await (name === "firefox" ? firefox.launchPersistentContext(profile, { headless: true })
    : chromium.launchPersistentContext(profile, { channel: "chrome", headless: true, args: ["--no-sandbox", "--disable-gpu"] }));
  try {
    for (const [context, forgets] of [[ordinary, false], [await browser.newContext(), name === "chromium"]]) {
      const page = await context.newPage();
      page.setDefaultTimeout(60_000);
      await page.goto(`${server.origin}/system/`);
      await page.waitForFunction(() => document.documentElement.dataset.dollyStatus === "ready");
      // The second save replaces the first.
      for (let save = 0; save < 2; save++) {
        assert.equal(await page.evaluate(() => __dolly.saveSession("work")), "work");
        assert.equal(await page.evaluate(() => document.documentElement.dataset.sessionForgets === "true"), forgets);
      }
      await context.close();
    }
  } finally {
    await ordinary.close();
    await rm(profile, { recursive: true, force: true });
  }
});
