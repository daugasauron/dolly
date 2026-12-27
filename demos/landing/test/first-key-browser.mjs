// The first key a visitor presses is home's, though the bar's window opens after home's: the landing with a bar
// that opens a window, then says nothing in it (no title, no size) until told. Enter pressed then opens the Terminal.
// Usage: node demos/landing/test/first-key-browser.mjs [chromium|firefox ...]
import assert from "node:assert/strict";
import { browserTest, composed, routeAttributes } from "../../../test/browser.mjs";
import { accent, firstFrame, frameBox, noCard, share, shell, until } from "./landing.mjs";

const slowBar = `#!/bin/slop
while ! grep -q ' home$' /tmp/cher/state; do sleep 0.02; done
{ while ! test -e /tmp/bar-speaks; do sleep 0.02; done; } > /dev/win/new
exec /usr/bin/tabs
`;

await browserTest("home's first key", { image: "landing", launch: noCard, timeout: 600_000 }, async ({ open }) => {
  const { page } = await open({ prompt: null, context: { viewport: { width: 1280, height: 800 } },
    ...await composed(["console"], [], { base: "landing", files: { "/bin/tabs": slowBar }, entry: "/bin/foreground /usr/bin/cher tabs & home",
      setup: page => routeAttributes(page, { links: { images: { href: "/images/", text: "The images" } } }) }) });
  await firstFrame(page);
  await page.waitForFunction(() => typeof __dolly.openConsole === "function");
  const state = async () => (await shell(page, "cat /tmp/cher/state")).output;
  await until("home, and a window that has said nothing", async () => /^window \d+ .* home\n(.*\n)*window \d+ .* \d+ $/m.test(await state()));
  const { frame } = await frameBox(page);
  await until("home's title", async () => await share(page, { x: 0, y: 0, width: Math.min(400, frame.width), height: 120 }, accent) > 0.004);
  await page.keyboard.press("Enter");
  await until("the terminal's window", async () => / terminal$/m.test(await state()), 10_000).catch(async error => {
    throw new Error(`${error.message}; cher's state:\n${await state()}`);
  });
  // The bar's window then speaks: it is the bar, and the terminal keeps the keyboard.
  await shell(page, "touch /tmp/bar-speaks");
  await until("the bar's tabs", async () => /^\d+ \d+ desktop$/m.test((await shell(page, "cat /tmp/cher/bar")).output), 10_000);
  assert.match(await state(), /^window \d+ \d+ \S*focused\S* .* terminal$/m);
});
