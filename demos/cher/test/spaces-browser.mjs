// Window spaces (aretha@0, host/aretha), as test/spaces.c checks them: built and run in a session.
// Usage: [DOLLY_BROWSER=firefox] node demos/cher/test/spaces-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { workbench } from "../../../test/browser.mjs";

for (const browser of browsers) await demoTest("window spaces", { image: "system", server: { fixtures: { "spaces.c": "demos/cher/test/spaces.c" } },
  browser, timeout: 300_000 }, async ({ server, open }) => {
  const { submit, text } = await open({ ...await workbench([], []),
    policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
  assert.equal(await submit(`curl -fsS ${server.origin}/fixture/spaces.c -o /tmp/spaces.c && cc -O1 /tmp/spaces.c -o /tmp/spaces && /tmp/spaces`),
    0, await text());
  assert.match(await text(), /^spaces: checks passed$/m);
});
