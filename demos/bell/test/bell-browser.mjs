// The bell's own page as a visitor meets it, on gpu@0 with a real adapter. shape: the first picture rings, the bench comes, one pull
// changes the kept bell, it rings, a reload keeps it. hang: one pull, HANG, the abbey, its bell rings, SHAPE IT leads back.
// Usage: [SHOTS=DIRECTORY] [DOLLY_BROWSER=firefox] node demos/bell/test/bell-browser.mjs [shape|hang ...]
import assert from "node:assert/strict";
import { chromium } from "playwright-core";
import { heardAudio, launchInstalledFirefox, meterAudio } from "../../../test/browser.mjs";
import { browsers } from "../../browsers.mjs";
import { delay, gpuWindow } from "../../browser.mjs";

process.env.DOLLY_PORT ??= "0";
const { server } = await import("../serve.mjs");
const [name] = browsers, W = 1280, H = 800;
const wide = Math.min(W / 10, H * 0.16), tool = i => [W / 2 + (i - 4.5) * wide, H - wide * 0.31]; // The bench's row of tools (bell.py).

const parts = {
  async shape({ page, bench, pull, kept, heard, press }) {
    const strike = () => press(W * 0.72, H * 0.6);
    await delay(1000);
    await strike(); // The first press may only wake the browser's sound.
    await heard("the first picture", strike);
    await bench("bench");
    const own = await pull();
    await delay(4000);
    await press(...tool(0));
    await delay(400);
    await heard("the pulled bell", () => press(W * 0.5, H * 0.6));
    assert.equal(await kept(), own);
    await page.reload();
    await bench("reloaded");
    assert.equal(await kept(), own, "the reload lost the bell");
  },
  async hang({ page, bench, pull, kept, heard, press, covered, shot }) {
    await bench("bench");
    const own = await pull();
    await delay(5000);
    await press(...tool(9));
    await page.mouse.move(W * 0.6, H * 0.3);
    await page.waitForFunction(() => !document.getElementById("wait").hidden, null, { timeout: 120_000 });
    await bench("abbey");
    await heard("the abbey's bell", () => press(W * 0.5, H * 0.45));
    for (const by of [60, 50, 72, 85]) {
      await press(W / 2 + by, H - 33);
      await delay(2500);
      if (await covered()) break;
    }
    assert.ok(await covered(), "SHAPE IT does not lead back");
    await bench("back");
    assert.equal(await kept(), own, "the way back lost the bell");
  },
};

const browser = await (name === "firefox" ? launchInstalledFirefox() : chromium.launch({ channel: "chrome", headless: false, args: ["--no-sandbox", ...gpuWindow] }));
try {
  for (const part of process.argv.length > 2 ? process.argv.slice(2) : Object.keys(parts)) {
    const began = Date.now(), page = await (await browser.newContext({ viewport: { width: W, height: H } })).newPage(), errors = [];
    page.on("pageerror", error => errors.push(error.message));
    await page.addInitScript(meterAudio);
    const shot = async what => { if (process.env.SHOTS) await page.screenshot({ path: `${process.env.SHOTS}/${name}-${part}-${what}.png` }); };
    const covered = () => page.evaluate(() => !document.getElementById("wait").hidden);
    const kept = () => page.evaluate(async () => {
      const settled = request => new Promise((good, bad) => { request.onsuccess = () => good(request.result); request.onerror = bad; });
      const base = await settled(indexedDB.open("dolly-bell", 1)), one = await settled(base.transaction("bells").objectStore("bells").get("bell.body"));
      base.close();
      return one ? `${one.bytes.length} ${new Uint8Array(await crypto.subtle.digest("SHA-256", one.bytes)).join()}` : "";
    });
    const press = async (x, y) => { await page.mouse.move(x, y); await page.mouse.down(); await delay(60); await page.mouse.up(); };
    const heard = async (what, act) => {
      await page.evaluate(() => { audioMeters.length = 0; });
      await act();
      for (const since = Date.now(); Math.max(...await heardAudio(page)) <= 0.002; await delay(200)) assert.ok(Date.now() - since < 15_000, `${what}: not heard`);
    };
    const bench = async what => {
      await page.waitForFunction(() => document.getElementById("wait").hidden, null, { timeout: 240_000 });
      await delay(4000);
      await shot(what);
    };
    const pull = async () => {
      const before = await kept();
      await press(...tool(3));
      await delay(500);
      await page.mouse.move(W * 0.58, H * 0.4);
      await page.mouse.down();
      for (let i = 1; i <= 20; i++) { await page.mouse.move(W * (0.58 + 0.27 * i / 20), H * (0.4 - 0.1 * i / 20)); await delay(30); }
      await page.mouse.up();
      for (const since = Date.now(); await kept() === before; await delay(500)) assert.ok(Date.now() - since < 60_000, "the pull is not kept");
      await shot("pulled");
      return kept();
    };
    try {
      await page.goto(`${server.origin}/play/`);
      await page.waitForFunction(() => { const start = document.getElementById("start"); return start.complete && start.naturalWidth; });
      await parts[part]({ page, bench, pull, kept, heard, press, covered, shot });
      assert.deepEqual(errors, []);
      console.log(`bell ${part}: ${name} passed in ${((Date.now() - began) / 1000).toFixed(1)}s`);
    } catch (error) {
      await shot("failed").catch(() => {});
      throw error;
    } finally {
      await page.context().close();
    }
  }
} finally {
  await browser.close();
  await server.close();
}
