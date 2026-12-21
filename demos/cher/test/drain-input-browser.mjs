// drain-input (demos/cher/drain-input.c), as cher's and phone-shell's sessions run it when their
// manager ends (drain.slop, their start script's tail): lines typed for the windows and still on
// their way when the manager exited are dropped, lines typed at the prompt are passed over, and only
// Enter alone lets the shell run, so none of those lines runs there.
// Usage: [DOLLY_BROWSER=firefox] node demos/cher/test/drain-input-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { workbench } from "../../../test/browser.mjs";

const fixtures = { "drain-input.c": "demos/cher/drain-input.c", "drain.slop": "demos/cher/test/drain.slop" };
for (const browser of browsers) await demoTest("drain input", { image: "system", server: { fixtures }, browser, timeout: 300_000 },
  async ({ server, open }) => {
    const { page, submit, text, waitText } = await open({ ...await workbench([], []),
      policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
    const fetched = Object.keys(fixtures).map(name => `curl -fsS ${server.origin}/fixture/${name} -o /tmp/${name}`).join(" && ");
    assert.equal(await submit(`${fetched} && cc -O1 /tmp/drain-input.c -o /tmp/drain-input && clear`), 0, await text());
    const marker = async () => {
      await page.keyboard.type("touch /tmp/drain-marker");
      await page.keyboard.press("Enter");
    };
    // The script's echo holds none of the lines below, which start a line of their own.
    const ended = submit("slop /tmp/drain.slop");
    ended.catch(() => {});
    // Two lines typed while the stand-in manager ends, two more at the prompt.
    await marker();
    await marker();
    await waitText(/^DRAIN-PROMPT/m);
    await marker();
    await marker();
    await page.keyboard.press("Enter");
    assert.equal(await ended, 0, await text());
    assert.match(await waitText(/^DRAIN-SHELL-OK$/m), /^MANAGER-ENDED$/m);
    assert.equal(await submit("test ! -e /tmp/drain-marker"), 0, `a line typed for the windows ran: ${await text()}`);
  });
