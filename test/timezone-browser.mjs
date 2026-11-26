// runtime@0 hands every image the browser's time zone as TZ, as it gives the
// clock, and libc shows that zone's time from the image's own rules (tzdata):
// in default, and in a shell on each desktop's files. The browser's zone here
// is not the machine's, and has a half hour.
import assert from "node:assert/strict";
import { browserTest, composed } from "./browser.mjs";

const context = { timezoneId: "Asia/Kolkata" };

await browserTest("time zone", { timeout: 600_000 }, async ({ open }) => {
  const desktops = await Promise.all(["x11-desktop", "desktop"].map(base => composed([], [], { base })));
  for (const image of [{}, ...desktops]) {
    const session = await open({ context, ...image });
    // The name is the browser's own answer: Chrome's is Asia/Calcutta, the zone's old name.
    const zone = await session.page.evaluate(() => Intl.DateTimeFormat().resolvedOptions().timeZone);
    assert.match(zone, /^Asia\/(?:Kolkata|Calcutta)$/);
    assert.equal(await session.submit(`test "$TZ" = ${zone} && test "$(date +%z)" = +0530`), 0, await session.text());
    await session.page.close();
  }
});
