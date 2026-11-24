// timezone@0: an image that declares it starts with the browser's time zone as
// TZ, and libc shows that zone's time from the image's own rules (tzdata); an
// image that does not declare it has no TZ and shows UTC, with the same rules
// installed. The browser's zone here is not the machine's, and has a half hour.
import assert from "node:assert/strict";
import { browserTest, composed } from "./browser.mjs";

const context = { timezoneId: "Asia/Kolkata" };
const packages = ["core", "posix", "display", "tzdata"];

await browserTest("time zone", { timeout: 300_000 }, async ({ open }) => {
  const declared = await open({ context, ...await composed(["runtime", "display", "input", "timezone"], packages) });
  // The name is the browser's own answer: Chrome's is Asia/Calcutta, the zone's old name.
  const zone = await declared.page.evaluate(() => Intl.DateTimeFormat().resolvedOptions().timeZone);
  assert.match(zone, /^Asia\/(?:Kolkata|Calcutta)$/);
  assert.equal(await declared.submit(`test "$TZ" = ${zone} && test "$(date +%z)" = +0530`), 0, await declared.text());

  const undeclared = await open({ context, ...await composed(["runtime", "display", "input"], packages) });
  assert.equal(await undeclared.submit('test -z "$TZ" && test "$(date +%z)" = +0000 && test "$(TZ=Asia/Kolkata date +%z)" = +0530'), 0,
    await undeclared.text());
});
