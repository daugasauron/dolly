// amy install of a large package (zig, some 63 MB) in default's terminal, each pack of the site
// answered late once the image is up, as over a slow connection: amy's one line says how many of
// the package's megabytes have come of the whole, a count that rises while the download lasts, to
// the whole.
// Usage: node test/amy-progress-browser.mjs [chromium|firefox ...]
import assert from "node:assert/strict";
import { browserTest } from "./browser.mjs";

const delay = ms => new Promise(resolve => setTimeout(resolve, ms));

await browserTest("amy progress", { browsers: ["chromium"], timeout: 300_000 }, async ({ open }) => {
  const { page, submit, text } = await open();
  await page.route("**/dist/packs/*", async route => {
    await delay(500);
    await route.continue();
  });
  let done = false;
  const installed = submit("amy install zig").finally(() => { done = true; });
  // Each count the line shows, as the terminal is read every 50 ms.
  const counts = [];
  for (; !done; await delay(50)) {
    const [, received, size] = (await text()).match(/^amy: fetching zig from \S+: ([\d.]+)\/([\d.]+) MB/m) ?? [];
    if (received !== undefined && counts.at(-1)?.received !== Number(received)) counts.push({ received: Number(received), size: Number(size) });
  }
  assert.equal(await installed, 0, await text());
  const shown = counts.map(({ received }) => received).join(" ");
  assert.ok(counts.length >= 3 && counts.every(({ size }, index) => size === counts[0].size && size > 50 &&
    (index === 0 || counts[index].received > counts[index - 1].received)), `the count rises by parts: ${shown}`);
  assert.match(await text(), new RegExp(`^amy: fetching zig from \\S+: ${counts[0].size.toFixed(1)}/${counts[0].size.toFixed(1)} MB$`, "m"));
  console.log(`amy progress: counts ${shown} of ${counts[0].size} MB`);
});
