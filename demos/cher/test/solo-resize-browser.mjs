// A page dragged through many sizes while solo shows a window that draws into its own buffer on the
// GPU (its surface): a second after the last size the window's picture is the page's, corner to
// corner, and no surface was asked for that the window had let go (gpu@0 warns of each).
// Usage: [DOLLY_BROWSER=firefox] node demos/cher/test/solo-resize-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest } from "../../browser.mjs";
import { shownColor } from "../../../test/browser.mjs";
import { until, windowSession } from "./windows.mjs";

// Screenshots show gpu@0's canvas in Firefox only without its present without readback (gpu-desktop.mjs).
const launch = { chromium: [], firefox: { "dom.webgpu.allow-present-without-readback": false } };
const sizes = [];
for (let step = 0; step < 40; step++) sizes.push([1400 - 25 * step, 860 - 14 * step]);
for (let step = 0; step < 40; step++) sizes.push([425 + 17 * step, 314 + 13 * step]);

for (const browser of browsers) await demoTest("solo, a page dragged", { image: "system", server: { fixtures: { "corners.c": "demos/cher/test/corners.c" } },
  webgpu: "window", browser, launch: launch[browser], timeout: 300_000 }, async ({ server, open }) => {
  const { page, submit, text } = await open({ ...await windowSession(server, ["whitney", "mojo", "max"]), viewport: { width: 1425, height: 874 } });
  const refused = [];
  page.on("console", message => { if (/Dolly GPU/.test(message.text())) refused.push(message.text()); });
  assert.equal(await submit(`curl -fsS ${server.origin}/fixture/corners.c -o /tmp/corners.c && ` +
    "cc /tmp/corners.c -lwhitney -ltina -lmojo-rt -lmojo-gpu -lm -o /tmp/corners"), 0, await text());
  submit("export DOLLY_WINDOWS=/dev/win; solo & /tmp/corners").catch(() => {});
  const wrong = async () => {
    const { x, y, width, height } = await page.evaluate(() => document.querySelector("#gpu-display").parentElement.getBoundingClientRect().toJSON());
    const seen = [];
    for (const [across, down, colour] of [[4, 4, [0xe0, 0x20, 0x20]], [width - 5, 4, [0x20, 0xc0, 0x20]], [4, height - 5, [0x20, 0x40, 0xe0]],
      [width - 5, height - 5, [0xe0, 0xc0, 0x20]]]) {
      const shown = await shownColor(page, x + across, y + down);
      if (shown.some((value, channel) => Math.abs(value - colour[channel]) > 8)) seen.push([across, down, shown]);
    }
    return seen;
  };
  await page.waitForFunction(() => !document.querySelector("#gpu-display").parentElement.hidden && __dolly.gpu.stats?.frames > 0, null, { timeout: 60_000 });
  await until("the window, before a drag", async () => (await wrong()).length === 0);
  for (const window of ["still", "moving"]) {
    if (window === "moving") await page.keyboard.press("a");
    for (const pause of [0, 16, 60, 120]) {
      for (const [width, height] of sizes) {
        await page.setViewportSize({ width, height });
        await delay(pause);
      }
      await delay(1000);
      assert.deepEqual(await wrong(), [], `a ${window} window a second after a drag in steps of ${pause} ms`);
    }
  }
  assert.deepEqual(refused, []);
});
