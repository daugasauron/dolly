// Keys typed before a manager's first window are that window's, all of them and in order, before the ones typed after it:
// solo and cher (CPU path). And cher alone leaves the page as it was for 3 s, for a first program to draw.
// Usage: [DOLLY_BROWSER=firefox] node demos/cher/test/early-keys-browser.mjs
import assert from "node:assert/strict";
import { delay, demoTest } from "../../browser.mjs";
import { browsers } from "../../browsers.mjs";
import { buildWindow, facts, pixels, until, windowFixture, windowSession } from "./windows.mjs";

const colour = [0x20, 0x40, 0x80], ground = [0x21, 0x21, 0x21];  // Between its two grounds, framed and tiled.

for (const browser of browsers) for (const manager of ["solo", "cher"]) await demoTest(`keys before ${manager}'s first window`,
  { image: "system", server: { fixtures: windowFixture }, browser, timeout: 240_000 }, async ({ server, open }) => {
  const session = await open(await windowSession(server)), { page, submit, text } = session;
  assert.equal(await submit(buildWindow(server)), 0, await text());
  const ended = submit(`export DOLLY_WINDOWS=/dev/win; ${manager} & manager=$!; sleep 10; /tmp/ws/window early 204080 400 300 /tmp/ws/log & window=$!; ` +
    `until grep -q '^key z' /tmp/ws/log 2> /dev/null; do sleep 0.1; done; kill $window $manager; wait $manager; true`);
  ended.catch(() => {});
  const shown = async () => (await pixels(page, [colour]))[0] > 1000;
  // The manager takes the page's keys right after the page's display.
  await page.waitForFunction(() => __dolly.transport.graphicsActive(), undefined, { timeout: 60_000, polling: 50 });
  if (manager === "cher") {
    const from = Date.now();
    await until("cher's own ground", async () => (await pixels(page, [ground]))[0] > 1000);
    assert.ok(Date.now() - from > 2500, `cher's ground alone after ${Date.now() - from} ms`);
  } else await delay(1000);
  await page.keyboard.type("before");
  assert.ok(!await shown(), "the window was there before the keys");
  await until("the window", shown);
  await page.keyboard.type("yz");
  assert.equal(await ended, 0, await text());
  const { log } = await facts(session, { log: "sed -n 's/^key //p' /tmp/ws/log | tr -d '\\n'" });
  assert.equal(log, "beforeyz");
});
