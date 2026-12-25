// Keys typed before a manager's first window are that window's, all of them and in order, before the ones typed after it:
// solo and cher (CPU path).
// Usage: [DOLLY_BROWSER=firefox] node demos/cher/test/early-keys-browser.mjs
import assert from "node:assert/strict";
import { demoTest } from "../../browser.mjs";
import { browsers } from "../../browsers.mjs";
import { buildWindow, facts, until, windowFixture, windowSession } from "./windows.mjs";

const reading = { solo: "/tmp/ws/said", cher: "/tmp/cher/pid" }; // Written once the manager has the keys.

for (const browser of browsers) for (const manager of ["solo", "cher"]) await demoTest(`keys before ${manager}'s first window`,
  { image: "system", server: { fixtures: windowFixture }, browser, timeout: 240_000 }, async ({ server, open }) => {
  const session = await open(await windowSession(server)), { page, submit, text } = session;
  assert.equal(await submit(buildWindow(server)), 0, await text());
  const keys = count => `until test "$(grep -c '^key' /tmp/ws/log 2> /dev/null)" = ${count}; do sleep 0.1; done`;
  const ended = submit(`export DOLLY_WINDOWS=/dev/win; ${manager} > /tmp/ws/said & manager=$!; until test -s ${reading[manager]}; do sleep 0.05; done; ` +
    `echo; echo type now; sleep 5; echo; echo opens now; /tmp/ws/window early 204080 400 300 /tmp/ws/log & window=$!; ${keys(6)}; echo; echo type on; ` +
    `${keys(8)}; kill $window $manager; wait $manager`);
  ended.catch(() => {});
  const said = words => until(words, async () => (await text()).split("\n").some(line => line.trim() === words));
  await said("type now");
  await page.keyboard.type("before");
  assert.ok(!(await text()).split("\n").some(line => line.trim() === "opens now"), "the window opened while the keys were typed: too slow a PC");
  await said("type on");
  await page.keyboard.type("ab");
  assert.equal(await ended, 0, await text());
  const { log } = await facts(session, { log: "sed -n 's/^key //p' /tmp/ws/log | tr -d '\\n'" });
  assert.equal(log, "beforeab");
});
