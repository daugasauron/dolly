// A window that asks for the pointer (its cursor "captured", tina's CAPTURED, as SDL's relative mode
// writes it), under cher and under solo: while it is focused the manager holds the page's pointer
// (input@0's relative mode) and gives the window its moves as MOTION records; once the window is gone
// the pointer is let go, with the manager still running. On the CPU's display.
// Usage: [DOLLY_BROWSER=firefox] node demos/cher/test/capture-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { workbench } from "../../../test/browser.mjs";
import { buildManagers, fetchManagers, managerFixtures, managerPackages, tinaFlags } from "./managers.mjs";

const fixtures = { ...managerFixtures, "window.c": "demos/cher/test/window.c" };

for (const browser of browsers) await demoTest("capture", { image: "system", server: { fixtures }, browser, timeout: 300_000 },
  async ({ server, open }) => {
  const { page, submit, text } = await open({ ...await workbench(["aretha", "gpu", "touch", "clipboard"], managerPackages),
    policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
  assert.equal(await submit(`${fetchManagers(server.origin)} && mkdir -p /tmp/ws/test && ` +
    `curl -fsS ${server.origin}/fixture/window.c -o /tmp/ws/test/window.c`), 0, await text());
  assert.equal(await submit(`${buildManagers(["cher", "solo"])} && cc ${tinaFlags} /tmp/ws/test/window.c -o /tmp/ws/window`), 0, await text());
  const held = () => page.evaluate(() => __dolly.inputTransport.relativePointerRequested());
  for (const manager of ["cher", "solo"]) {
    // The window ends once it has its moves, and the manager four seconds on.
    const ended = submit(`export DOLLY_WINDOWS=/dev/win; rm -f /tmp/ws/aim.log; /tmp/ws/${manager} & m=$!; ` +
      "/tmp/ws/window aim ff4040 320 200 /tmp/ws/aim.log captured & w=$!; " +
      "until grep -q 'motion 30000 -20000' /tmp/ws/aim.log 2>/dev/null; do sleep 0.1; done; kill $w; wait $w; " +
      "sleep 4; kill $m; wait $m; true");
    ended.catch(() => {});
    await page.waitForFunction(() => __dolly.inputTransport.relativePointerRequested(), undefined, { timeout: 120_000, polling: 100 });
    // Twenty moves of (1.5, -1) CSS pixels.
    await page.evaluate(async () => {
      for (let sample = 0; sample < 20; sample++) {
        __dolly.inputTransport.pushPointerMotion({ movementX: 1.5, movementY: -1 });
        await new Promise(painted => requestAnimationFrame(painted));
      }
    });
    await page.waitForFunction(() => !__dolly.inputTransport.relativePointerRequested(), undefined, { timeout: 3000, polling: 50 })
      .catch(async () => assert.fail(`${manager} still holds the pointer after the window: ${await held()}; ${await text()}`));
    assert.equal(await ended, 0, await text());
  }
  console.log(`capture ${browser}: under cher and solo the window asking held the pointer, got its moves and let it go`);
});
