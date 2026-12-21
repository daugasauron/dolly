// The landing's applications that draw the page themselves, on gpu@0 with a real adapter, on the
// private X display DISPLAY names (Chrome on Vulkan, or the installed Firefox), on a desktop's page
// and a phone's: the Sheets tile (its key, or a finger's tap) fetches GridCraft and its dialogs,
// GridCraft opens its sales workbook over cher (the sheet's cells light, where home was dark), and
// its close gives the page back to home: Ctrl+Alt+W on the desktop, the browser's Back on the phone.
// Opened again it fetches nothing. Prints the bytes and seconds it measured.
// Usage: [DOLLY_BROWSER=firefox] node demos/landing/test/landing-gpu-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { phone, phoneContext } from "../../../test/browser.mjs";
import { accent, arrive, home, mebibytes, seconds, share, tiles, until } from "./landing.mjs";

// Screenshots show gpu@0's canvas in Firefox only without its present without readback (gpu-desktop.mjs).
const launch = { chromium: [], firefox: { "dom.webgpu.allow-present-without-readback": false } };

for (const browser of browsers) for (const device of ["desktop", "phone"]) {
  await demoTest(`landing's applications on a ${device}`, { image: "landing", webgpu: "window", browser, launch: launch[browser], timeout: 900_000 },
    async ({ open }) => {
      let fetched = 0;
      const started = Date.now();
      const { page } = await open({ prompt: null, ...device === "phone" ? { device: phoneContext(browser) } : { viewport: { width: 1600, height: 900 } },
        setup: page => page.on("response", response => { fetched += Number(response.headers()["content-length"] ?? 0); }) });
      const { box, homeTab, measured } = await arrive(page, started, () => fetched);
      await home(page, homeTab);
      const whole = { x: box.x, y: box.y, width: box.width, height: box.height };
      const at = ({ x, y, width, height }) => [box.x + (x + width / 2) * box.scale, box.y + (y + height / 2) * box.scale];
      const fingers = device === "phone" ? await phone(browser, page) : null;
      for (const round of ["fetched and opened", "opened again"]) {
        const before = fetched, asked = Date.now();
        if (fingers) await fingers.tap(at((await tiles(page)).Sheets));
        else await page.keyboard.press("s");
        await until("GridCraft's sheet on the page", async () => await share(page, whole, "light") > 0.25, 600_000);
        measured[`Sheets ${round} (s)`] = seconds(Date.now() - asked);
        if (round === "fetched and opened") measured["Sheets fetched (MiB)"] = mebibytes(fetched - before);
        else assert.ok(fetched - before < 64 * 1024, `opening GridCraft again fetched ${fetched - before} bytes`);
        const closing = Date.now();
        if (fingers) await page.goBack();
        else await page.keyboard.press("Control+Alt+w");
        await until("home again", async () => await share(page, whole, "light") < 0.02 && await share(page, homeTab, accent) > 0.9);
        measured[`Sheets closed, ${round} (s)`] = seconds(Date.now() - closing);
        await until("the Sheets tile ready", async () => (await tiles(page)).Sheets.state === "ready");
      }
      console.log(`landing's applications on a ${device}, ${browser}: ${JSON.stringify(measured)}`);
    });
}
