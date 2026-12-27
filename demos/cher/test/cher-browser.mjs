// The window system in one session, drawn on the CPU into the display's frames, each step a session's
// script that starts the managers and programs and ends them:
// - window spaces (aretha@0, host/aretha), as spaces.c checks them;
// - two windows of window.c under cher: a click focuses and raises a window and the keys at once
//   after it go there, a press in the window's own pixels; a copy in one (Ctrl+C, to /dev/clip) is
//   pasted in the other (Ctrl+V); the close controls end both. Dragging, minimizing, maximizing: the
//   landing's windows-browser.mjs;
// - cher's workspaces and keys (bindings.mojo), from a keys file: the bar on every workspace, a window
//   placed by its title, F1 and F2 and a spam of them, the leader's panel and its group that stays,
//   halves of halves, a step back, a click that ends it, and what reaches the focused window;
// - a window that asks for the pointer (its cursor `captured`), under cher and under solo: held while
//   it is focused, its moves MOTION records, let go once it is gone, the manager still running;
// - a nested space: under solo, nest shows a window of its own space, which a key reaches through
//   solo and nest; nest ended, the inner window is told CLOSE;
// - drain-input, as the sessions run it when their manager ends (drain.slop, their start script's
//   tail): lines typed for the windows and at the prompt are dropped, only Enter alone goes on, and
//   none of those lines runs.
// Usage: [DOLLY_BROWSER=firefox] node demos/cher/test/cher-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { buildWindow, click, drawing, facts, frames, opened, pixels, shows, until, windowFixture, windowSession } from "./windows.mjs";

const fixtures = { ...windowFixture, "spaces.c": "demos/cher/test/spaces.c", "drain.slop": "demos/cher/test/drain.slop" };
const red = [0xff, 0x40, 0x40], blue = [0x40, 0x60, 0xff], white = [0xff, 0xff, 0xff];
const accent = [0xf2, 0xd4, 0x5c], dark = [0x26, 0x26, 0x26], bar = [0x16, 0x16, 0x16], desktop = [0x1c, 0x1c, 0x1c];
// Firefox's clipboard testing pref lets the page read a paste without a prompt.
const launch = { chromium: [], firefox: { "dom.events.testing.asyncClipboard": true } };

async function twoWindows({ page, submit, text }) {
  // cher's frame (desk.mojo) on a page of scale 1: a title bar of 24 pixels over a window, a border of
  // 1, the close control the last of four 28 wide at the bar's right end. Windows open cascaded from
  // (40, 64), 32 apart.
  const one = { x: 40, y: 64 }, two = { x: 72, y: 96 }, size = { width: 480, height: 320 };
  const closeBox = ({ x, y }) => [x + size.width + 1 - 14, y - 1 - 12];
  const before = await frames(page);
  const ended = submit("export DOLLY_WINDOWS=/dev/win; HOME=/tmp/none cher & cher=$!; " +
    `/tmp/ws/window one ff4040 480 320 /tmp/ws/one.log & one=$!; ${opened(1)}; ` +
    "/tmp/ws/window two 4060ff 480 320 /tmp/ws/two.log & two=$!; wait $one; wait $two; kill $cher; wait $cher");
  ended.catch(() => {});
  await drawing(page, before);
  // The second over the first and focused: its title bar in the accent.
  await shows(page, one.x + 10, one.y + 100, red, "window one");
  await shows(page, two.x + size.width - 10, two.y + size.height - 20, blue, "window two");
  await shows(page, two.x + 100, two.y - 12, accent, "window two's title bar");
  await click(page, one.x + 10, one.y + 100);
  await page.keyboard.type("abc");
  await shows(page, two.x + 100, two.y + 100, red, "window one raised");
  await click(page, two.x + size.width - 10, two.y + 200);
  await page.keyboard.type("xyz");
  await shows(page, two.x + 100, two.y + 100, blue, "window two raised");
  // The copy in /dev/clip, which the page offers to the browser's clipboard; the paste the browser's
  // text in /dev/clip again, then its chord, routed by cher: window two's fifth key (x, y, z, Control,
  // v), each a white mark 8 wide in its bottom rows.
  await click(page, one.x + 10, one.y + 100);
  await page.evaluate(() => { delete document.documentElement.dataset.clipboardCopy; });
  await page.keyboard.press("Control+c");
  await page.waitForFunction(() => document.documentElement.dataset.clipboardCopy === "copied");
  await click(page, two.x + size.width - 10, two.y + 200);
  await page.keyboard.press("Control+v");
  await shows(page, two.x + 4 + 4 * 10 + 4, two.y + size.height - 8, white, "the paste's mark");
  await click(page, ...closeBox(two));
  await click(page, ...closeBox(one));
  assert.equal(await ended, 0, await text());
  const logged = await facts({ submit, text }, {
    keys1: "sed -n 's/^key //p' /tmp/ws/one.log | head -3 | tr -d '\\n'", keys2: "sed -n 's/^key //p' /tmp/ws/two.log | head -3 | tr -d '\\n'",
    press1: "grep -cx 'press 10 100 0' /tmp/ws/one.log", press2: `grep -cx 'press ${size.width - 10} 200 0' /tmp/ws/two.log`,
    paste2: "sed -n 's/^paste //p' /tmp/ws/two.log" });
  assert.deepEqual(logged, { keys1: "abc", keys2: "xyz", press1: "2", press2: "2", paste2: "copied by one" });
}

const keys = ["leader C-;", "place three second", "place two 2", "F3 workspace third # a mistake", "F1 workspace 1 # one", "F2 workspace 2 # two",
  "start 4 three /tmp/ws/window three 40c040 300 200 /tmp/ws/three.log", "F4 workspace 4 # four",
  "leader+1 workspace 1 # one", "leader+2 workspace 2 # two", "leader+w group window", "window+1-9 move # to 1-9",
  "leader+c group cher stay", "cher+f fullscreen # full", "cher+ArrowLeft/h align left # left half",
  "cher+ArrowUp/k align top # top half", "cher+m align max # whole screen", "leader+q close # close"];

async function workspaces({ page, submit, text }) {
  assert.equal(await submit(`mkdir -p /tmp/home/.config/cher && printf '%s\\n' ${keys.map(line => `'${line}'`).join(" ")} > /tmp/home/.config/cher/keys`), 0, await text());
  const before = await frames(page);
  const ended = submit("export DOLLY_WINDOWS=/dev/win; HOME=/tmp/home cher & cher=$!; bar & bar=$!; " +
    `/tmp/ws/window one ff4040 300 200 /tmp/ws/one.log & one=$!; ${opened(2)}; ` +
    "/tmp/ws/window two 4060ff 300 200 /tmp/ws/two.log & two=$!; wait $one; wait $two; kill $bar $cher; wait $cher; true");
  ended.catch(() => {});
  await drawing(page, before);
  const { width, height } = await page.evaluate(() => { const { width, height } = document.querySelector("#display"); return { width, height }; });
  const at = (x, y, colour, what) => shows(page, x, y, colour, what);
  const leader = "Control+;";
  const press = async (...keys) => { for (const key of keys) await page.keyboard.press(key); };
  await at(width - 4, 4, bar, "the bar");
  await at(150, 170, red, "window one as it opened");
  await click(page, width - 8, height - 8);  // The page's keys: a click on the desktop.
  await press(leader, "c", "m", leader);
  await at(width / 2, height / 2, red, "window one the whole screen");
  await at(width - 8, height - 8, red, "window one to the corner");
  // Window two opened on workspace 2: shown by F2, the bar still there, made the whole screen; F1 back.
  await press("F2");
  await at(width - 4, 4, bar, "the bar on workspace 2");
  await at(150, 170, blue, "window two as it opened");
  await press(leader, "c", "m", leader);
  await at(width / 2, height / 2, blue, "workspace 2");
  await press("F1");
  await at(width / 2, height / 2, red, "workspace 1");
  // A key whose action cannot be done, as a line that cannot be read above, leaves cher and its windows.
  await press("F3");
  // Spammed, the switches end on the last key pressed.
  for (let i = 0; i < 20; i++) await press(i % 2 ? "F1" : "F2");
  await press("F2");
  await at(width / 2, height / 2, blue, "workspace 2 after a spam");
  // The leader: the panel of the keys that may follow, on the left; its 1 switches, the panel gone.
  await press(leader);
  await at(8, 60, dark, "the keys panel on the left");
  await press("1");
  await at(width / 2, height / 2, red, "workspace 1 by the leader");
  await at(8, 60, red, "the panel gone");
  // The cher group stays: the left half, then its top half, then that quarter's left half, the panel up.
  await press(leader, "c", "ArrowLeft");
  await at(width / 4, height / 2, red, "the left half");
  await at(width * 3 / 4, height / 2, desktop, "the right half empty");
  await press("k");
  await at(width / 4, height * 3 / 4, desktop, "below the quarter empty");
  await at(width / 4, height / 4, red, "the top left quarter");
  await at(8, 60, dark, "the panel still up");
  await press("h");
  await at(width * 3 / 8, height / 4, desktop, "the quarter's right half empty");
  await at(width / 8, height / 4, red, "the quarter's left half");
  // b steps back to the leader's keys, b again ends it; a click ends it too.
  await press("b");
  await at(8, 60, dark, "the panel back at the leader's keys");
  await press("b");
  await at(8, 60, red, "the panel gone after b, b");
  await press(leader, "c");
  await at(8, 60, dark, "the panel for a click");
  await click(page, width * 3 / 4, height * 3 / 4);
  await at(8, 60, red, "the panel gone after a click");
  await press(leader, "c", "f", leader);
  await at(width - 4, height - 4, red, "full again");
  // A program that waits on a workspace is started as that is shown, and opens there.
  await press("F4");
  await at(230, 250, [0x40, 0xc0, 0x40], "window three on workspace 4");
  await press(leader, "q");
  await at(230, 250, desktop, "workspace 4 empty again");
  await press("F1");
  await at(width - 4, height - 4, red, "workspace 1 as it was");
  // Keys bound to nothing go to the focused window, bound ones do not; the leader's q closes each.
  await press("x", "Alt+1", leader, "q");
  await at(width / 2, height / 2, desktop, "workspace 1 empty");
  await press("F2", leader, "q");
  assert.equal(await ended, 0, await text());
  assert.equal(await submit("grep -q 'key x' /tmp/ws/one.log && grep -q 'key 1' /tmp/ws/one.log && " +
    "! grep -q 'key F1' /tmp/ws/one.log && ! grep -q 'key F2' /tmp/ws/two.log && ! grep -q 'key ;' /tmp/ws/one.log"), 0,
  "a key bound to nothing reaches its window, a bound one does not");
}

async function capture({ page, submit, text }, manager) {
  // The window ends once it has its moves, and the manager four seconds on.
  const ended = submit(`export DOLLY_WINDOWS=/dev/win; rm -f /tmp/ws/aim.log; HOME=/tmp/none ${manager} & m=$!; ` +
    "/tmp/ws/window aim ff4040 320 200 /tmp/ws/aim.log captured & w=$!; " +
    "until grep -q 'motion 30000 -20000' /tmp/ws/aim.log 2>/dev/null; do sleep 0.1; done; kill $w; wait $w; " +
    "sleep 4; kill $m; wait $m; true");
  ended.catch(() => {});
  await page.waitForFunction(() => __dolly.inputTransport.relativePointerRequested(), undefined, { timeout: 60_000, polling: 50 });
  // Twenty moves of (1.5, -1) CSS pixels.
  await page.evaluate(async () => {
    for (let sample = 0; sample < 20; sample++) {
      __dolly.inputTransport.pushPointerMotion({ movementX: 1.5, movementY: -1 });
      await new Promise(painted => requestAnimationFrame(painted));
    }
  });
  await page.waitForFunction(() => !__dolly.inputTransport.relativePointerRequested(), undefined, { timeout: 3000, polling: 50 })
    .catch(() => assert.fail(`${manager} still holds the pointer after the window`));
  assert.equal(await ended, 0, await text());
}

async function nested({ page, submit, text }) {
  const inner = [0x20, 0xff, 0x20];
  const ended = submit("export DOLLY_WINDOWS=/dev/win; solo & solo=$!; nest '/tmp/ws/window inner 20ff20 300 200 /tmp/ws/inner.log' & nest=$!; " +
    "until grep -q '^key' /tmp/ws/inner.log 2> /dev/null; do sleep 0.2; done; kill $nest; wait $nest; " +
    "until grep -q '^frames' /tmp/ws/inner.log; do sleep 0.2; done; kill $solo; wait $solo; true");
  ended.catch(() => {});
  // The inner window's 300 by 200 pixels, framed by nest's desk, but for its white bar.
  await until("the inner window on the page", async () => (await pixels(page, [inner]))[0] > 50_000, 60_000);
  await page.keyboard.press("KeyA");
  assert.equal(await ended, 0, await text());
  assert.equal(await submit("grep -qx 'key a' /tmp/ws/inner.log"), 0, "the key reached the inner window");
}

async function drained({ page, submit, text, waitText }) {
  const marker = async () => {
    await page.keyboard.type("touch /tmp/drain-marker");
    await page.keyboard.press("Enter");
  };
  // The script's echo holds none of the lines below, which start a line of their own.
  const ended = submit("clear; slop /tmp/ws/drain.slop");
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
}

for (const browser of browsers) await demoTest("cher", { image: "system", server: { fixtures }, browser, launch: launch[browser], timeout: 300_000 },
  async ({ server, open }) => {
    const session = await open(await windowSession(server)), { submit, text } = session;
    assert.equal(await submit(`${buildWindow(server)} && ${["spaces.c", "drain.slop"].map(name => `curl -fsS ${server.origin}/fixture/${name} -o /tmp/ws/${name}`).join(" && ")}`), 0, await text());
    const steps = { spaces: async () => assert.equal(await submit("cc -O1 /tmp/ws/spaces.c -o /tmp/ws/spaces && /tmp/ws/spaces"), 0, await text()),
      "two windows": twoWindows, workspaces, "capture under cher": session => capture(session, "cher"),
      "capture under solo": session => capture(session, "solo"), nested, drained };
    for (const [name, step] of Object.entries(steps)) {
      const started = performance.now();
      await step(session).catch(error => { throw new Error(`${name}: ${error.message}`, { cause: error }); });
      console.log(`cher ${browser}: ${name} in ${((performance.now() - started) / 1000).toFixed(1)}s`);
    }
  });
