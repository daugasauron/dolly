// The landing's applications that draw the page themselves, on gpu@0 with a real adapter, on the
// private X display DISPLAY names (Chrome on Vulkan, or the installed Firefox), on a desktop's page
// and a phone's: GridCraft's tile (a click, or a finger's tap) fetches GridCraft and its dialogs,
// GridCraft opens its sales workbook over cher (gpu@0's canvas shown, its sheet's cells light), and
// its close gives the page back to home: Ctrl+Alt+W on the desktop, the browser's Back on the phone.
// Opened again it fetches nothing. Prints the bytes and seconds it measured.
// Usage: [DOLLY_BROWSER=firefox] node demos/landing/test/landing-gpu-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { phone, phoneContext } from "../../../test/browser.mjs";
import { accent, arrive, fetched, home, lightShare, mebibytes, openTile, seconds, share, tiles, until } from "./landing.mjs";

// Screenshots show gpu@0's canvas in Firefox only without its present without readback (gpu-desktop.mjs).
const launch = { chromium: [], firefox: { "dom.webgpu.allow-present-without-readback": false } };

for (const browser of browsers) for (const device of ["desktop", "phone"]) {
  await demoTest(`landing's applications on a ${device}`, { image: "landing", webgpu: "window", browser, launch: launch[browser], timeout: 900_000 },
    async ({ server, open }) => {
      const started = Date.now();
      const { page } = await open({ prompt: null, ...device === "phone" ? { device: phoneContext(browser) } : { viewport: { width: 1600, height: 900 } } });
      const { box, homeTab, measured } = await arrive(page, started, server);
      try {
        await home(page, homeTab);
        const whole = { x: box.x, y: box.y, width: box.width, height: box.height };
        const fingers = device === "phone" ? await phone(browser, page) : null;
        for (const round of ["fetched and opened", "opened again"]) {
          const before = fetched(server), drawn = await page.evaluate(() => __dolly.gpu?.stats?.frames ?? 0), asked = Date.now();
          await openTile(page, box, "GridCraft", fingers);
          // gpu@0's canvas is the page's once GridCraft draws: a frame of it counted, then seen.
          await page.waitForFunction(drawn => __dolly.gpu?.active && __dolly.gpu.stats?.frames > drawn + 2, drawn, { timeout: 600_000, polling: 20 });
          measured[`GridCraft ${round} (s)`] = seconds(Date.now() - asked);
          await until("GridCraft's sheet on the page", async () => await lightShare(page, whole) > 0.25, 30_000);
          if (round === "fetched and opened") measured["GridCraft fetched (MiB)"] = mebibytes(fetched(server).all - before.all);
          else assert.equal(fetched(server).packs - before.packs, 0, "opening GridCraft again fetched no pack");
          const closing = Date.now();
          if (fingers) await page.goBack();
          else await page.keyboard.press("Control+Alt+w");
          await page.waitForFunction(() => !__dolly.gpu?.active, undefined, { timeout: 60_000, polling: 20 });
          await until("home again", async () => await share(page, homeTab, accent) > 0.9);
          measured[`GridCraft closed, ${round} (s)`] = seconds(Date.now() - closing);
          await until("GridCraft's tile ready", async () => (await tiles(page)).GridCraft.state === "ready");
        }
      } finally {
        // What was measured, also where the test stops.
        console.log(`landing's applications on a ${device}, ${browser}: ${JSON.stringify(measured)}`);
      }
    });
}
