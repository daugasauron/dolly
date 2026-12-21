// drain-input (demos/cher/drain-input.c), as cher's and phone-shell's sessions run it when their
// manager ends: lines typed for the windows and still on their way when the manager exited are
// dropped, and the recovery shell waits for a fresh Enter, so none of them runs there.
// Usage: [DOLLY_BROWSER=firefox] node demos/cher/test/drain-input-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { workbench } from "../../../test/browser.mjs";

for (const browser of browsers) await demoTest("drain input", { image: "system",
  server: { fixtures: { "drain-input.c": "demos/cher/drain-input.c" } }, browser, timeout: 300_000 }, async ({ server, open }) => {
  const { page, submit, text, waitForText } = await open({ ...await workbench([], []),
    policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
  assert.equal(await submit(`curl -fsS ${server.origin}/fixture/drain-input.c -o /tmp/drain-input.c && ` +
    "cc -O1 /tmp/drain-input.c -o /tmp/drain-input"), 0, await text());
  // A manager that ends two seconds later, then the start script's tail.
  const ended = submit("sleep 2; printf 'MANAGER-ENDED\\n'; /tmp/drain-input 'DRAIN-PROMPT '; echo DRAIN-SHELL-OK");
  ended.catch(() => {});
  // Two lines typed meanwhile: the prompt's fresh line would take one, the shell would run the other.
  for (let line = 0; line < 2; ++line) {
    await page.keyboard.type("touch /tmp/drain-marker");
    await page.keyboard.press("Enter");
  }
  await waitForText(/DRAIN-PROMPT/);
  await page.keyboard.press("Enter");
  assert.equal(await ended, 0, await text());
  assert.match(await text(), /DRAIN-SHELL-OK/);
  assert.equal(await submit("test ! -e /tmp/drain-marker"), 0, `a line typed before the prompt ran: ${await text()}`);
});
