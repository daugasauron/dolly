// A program that had to be installed opens while somebody types: the keys stay in the window in use, and the new one is
// beside it. One for which nobody typed meanwhile takes them.
// Usage: [DOLLY_BROWSER=firefox] node demos/cher/test/install-keys-browser.mjs
import assert from "node:assert/strict";
import { delay, demoTest } from "../../browser.mjs";
import { browsers } from "../../browsers.mjs";
import { buildWindow, facts, pixels, until, windowFixture, windowSession } from "./windows.mjs";

const colours = { one: [0x20, 0x40, 0x80], two: [0x80, 0x20, 0x40], three: [0x20, 0x80, 0x40] };
const window = name => `/tmp/ws/window ${name} ${Buffer.from(colours[name]).toString("hex")} 400 300 /tmp/ws/${name} &`;
const key = letter => `until grep -q '^key ${letter}' /tmp/ws/one /tmp/ws/two /tmp/ws/three 2> /dev/null; do sleep 0.1; done`;

for (const browser of browsers) await demoTest("keys while a program is installed", { image: "system", server: { fixtures: windowFixture }, browser, timeout: 240_000 }, async ({ server, open }) => {
  const session = await open(await windowSession(server)), { page, submit, text } = session;
  assert.equal(await submit(buildWindow(server)), 0, await text());
  const ended = submit(`export DOLLY_WINDOWS=/dev/win; tell() { echo "$1" > /tmp/cher/command; kill -USR1 $(cat /tmp/cher/pid); sleep 0.5; }; ` +
    `cher & cher=$!; sleep 1; bar & bar=$!; ${window("one")} one=$!; until grep -q 'focus 1' /tmp/ws/one 2> /dev/null; do sleep 0.1; done; ` +
    `tell 'asked two'; ${key("a")}; tell 'opens two'; ${window("two")} two=$!; ${key("c")}; grep ' two$' /tmp/cher/state > /tmp/ws/state; ` +
    `tell 'asked three'; tell 'opens three'; ${window("three")} three=$!; ${key("d")}; kill $one $two $three $bar $cher; wait $cher; true`);
  ended.catch(() => {});
  const shown = name => until(`the window ${name}`, async () => (await pixels(page, [colours[name]]))[0] > 1000);
  await shown("one");
  await delay(2000);  // `asked two` is with cher.
  await page.keyboard.type("a");
  await shown("two");
  await page.keyboard.type("bc");
  await shown("three");
  await page.keyboard.type("d");
  assert.equal(await ended, 0, await text());
  const keys = name => `sed -n 's/^key //p' /tmp/ws/${name} | tr -d '\\n'`;
  assert.deepEqual(await facts(session, { one: keys("one"), two: "grep -c '^key ' /tmp/ws/two", three: keys("three"), beside: "grep -c beside /tmp/ws/state" }),
    { one: "abc", two: "0", three: "d", beside: "1" });
});
