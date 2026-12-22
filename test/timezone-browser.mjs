// runtime@0 hands an image the browser's time zone as TZ, as it gives the
// clock, and libc shows that zone's time from the image's own rules (tzdata).
// The browser's zone here is not the machine's, and has a half hour.
import assert from "node:assert/strict";
import { browserTest } from "./browser.mjs";

await browserTest("time zone", {}, async ({ open }) => {
  const { page, submit, text } = await open({ context: { timezoneId: "Asia/Kolkata" } });
  // The name is the browser's own answer: Chrome's is Asia/Calcutta, the zone's old name.
  const zone = await page.evaluate(() => Intl.DateTimeFormat().resolvedOptions().timeZone);
  assert.match(zone, /^Asia\/(?:Kolkata|Calcutta)$/);
  assert.equal(await submit(`test "$TZ" = ${zone} && test "$(date +%z)" = +0530`), 0, await text());
});
