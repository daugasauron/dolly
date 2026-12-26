// Ladybird on whitney: two tabs whose pages each ask for a colour, the second while the first's question
// still stands. Each page gets the answer given to its own, with the first letter typed the moment the
// dialog is up. Then a page proposes more text than the field holds, and Enter answers it.
// Usage: [DOLLY_BROWSER=firefox] node demos/ladybird/test/ladybird-dialogs-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest } from "../../browser.mjs";
import { drawing, pixels, shows, until, windowSession } from "../../cher/test/windows.mjs";

const fixtures = { "dialogs.html": "demos/ladybird/test/fixtures/dialogs.html" };
const green = [0x20, 0xa0, 0x50], blue = [0x20, 0x50, 0xc0], empty = [20, 20, 20], lime = [0, 0xff, 0], aqua = [0, 0xff, 0xff];

for (const browser of browsers) await demoTest("ladybird's dialogs", { image: "system", server: { fixtures }, browser, timeout: 600_000 },
  async ({ server, open }) => {
  const { page, submit, text } = await open(await windowSession(server, ["ladybird-whitney", "whitney-fonts"], ["dso", "threads"]));
  const url = question => `${server.origin}/fixture/dialogs.html?${question}`;
  const ended = submit("export DOLLY_WINDOWS=/dev/win HOME=/tmp/lb; mkdir -p /tmp/lb; solo > /tmp/solo.out 2>&1 & s=$!; " +
    `ladybird '${url(12000)}' '${url(14000)}' > /tmp/lb.out 2>&1; e=$?; kill $s; cat /tmp/lb.out; echo "LADYBIRD $e"`);
  ended.catch(() => {});
  await drawing(page, 0);
  const height = await page.evaluate(() => document.querySelector("#display").height);
  const foot = [8, height - 8];
  // A dialog dims the page under it.
  const asked = (what, ground = green) => shows(page, ...foot, ground.map(value => value * 0.6), `a question over ${what}`);
  await until("the page", async () => (await pixels(page, [green], { x: foot[0], y: foot[1], width: 1, height: 1 }))[0] === 1, 90_000);
  await asked("the first page");
  await delay(6000);  // The other page asks too.
  await page.keyboard.type("lime");
  await page.keyboard.press("Enter");
  await asked("the other page", empty);  // Never in front before, it can't paint while it asks.
  await page.keyboard.type("aqua");
  await page.keyboard.press("Enter");
  await shows(page, ...foot, aqua, "the second question's page");
  await page.keyboard.press("Control+Tab");
  await shows(page, ...foot, lime, "the first question's page");
  await page.keyboard.press("Control+KeyL");
  await page.keyboard.type(url("8000&cut"));
  await page.keyboard.press("Enter");
  await shows(page, ...foot, green, "the page that proposes too much");
  await asked("it");
  await page.keyboard.press("Enter");
  await shows(page, ...foot, blue, "its answer");
  await page.keyboard.press("Control+KeyW");
  await shows(page, ...foot, aqua, "the tab left");
  await page.keyboard.press("Control+KeyW");
  assert.equal(await ended, 0, await text());
  assert.match(await text(), /LADYBIRD 0/);
});
