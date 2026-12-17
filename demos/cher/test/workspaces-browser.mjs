// cher's workspaces and keys (demos/cher/bindings.mojo, desk.mojo), from a keys file in the session's
// ~/.config/cher/keys with `layout tiled`: bar (demos/cher/bar.c) across the top on every workspace,
// two windows of test/window.c each its workspace's one tile, the second placed on workspace 2 by its
// title. F2 and F1 switch, and a spam of them ends on the last one pressed; the leader shows the panel
// of the keys that may follow on the right, and its 2 switches; the cher group's t makes the workspace
// windowed (the window in the middle), its ArrowLeft puts it on the left half and its f makes it full;
// keys bound to nothing (x, Alt+1) reach the focused window and bound ones do not; the leader's q
// closes the focused window. On gpu@0 with a real adapter, and on the CPU into the display's frames.
// Usage: [DOLLY_BROWSER=firefox] node demos/cher/test/workspaces-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { workbench } from "../../../test/browser.mjs";
import { buildManagers, fetchManagers, managerFixtures, managerPackages, tinaFlags } from "./managers.mjs";

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const fixtures = { ...managerFixtures, "window.c": "demos/cher/test/window.c" };
const keys = ["leader C-;", "layout tiled", "panel right", "place two 2", "F1 workspace 1 # one", "F2 workspace 2 # two",
  "leader+1 workspace 1 # one", "leader+2 workspace 2 # two", "leader+w group window", "window+1-9 move # to 1-9",
  "leader+c group cher", "cher+t layout # tiled or windowed", "cher+f fullscreen # full", "cher+ArrowLeft align left # left half",
  "leader+q close # close"];
const launch = { chromium: [], firefox: { "dom.webgpu.allow-present-without-readback": false } };

for (const browser of browsers) for (const adapter of [true, false]) await demoTest(adapter ? "cher's workspaces" : "cher's workspaces on the CPU",
  { image: "system", server: { fixtures }, webgpu: adapter && "window", browser, launch: adapter ? launch[browser] : undefined,
    timeout: 300_000 }, async ({ server, open }) => {
  const { page, submit, text } = await open({ ...await workbench(["gpu", "clipboard"], managerPackages),
    policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
  assert.equal(await submit(`${fetchManagers(server.origin)} && mkdir -p /tmp/ws/test /tmp/home/.config/cher && ` +
    `curl -fsS ${server.origin}/fixture/window.c -o /tmp/ws/test/window.c`), 0, await text());
  assert.equal(await submit(`(${buildManagers(["cher"])} && cd /tmp/ws && cc -O2 ${tinaFlags} bar.c text.c -o bar && cc ${tinaFlags} test/window.c -o window) > /tmp/build.log 2>&1`),
    0, await text());
  assert.equal(await submit(`printf '%s\\n' ${keys.map(line => `'${line}'`).join(" ")} > /tmp/home/.config/cher/keys`), 0, await text());
  const ended = submit("export DOLLY_WINDOWS=/dev/win; HOME=/tmp/home /tmp/ws/cher & cher=$!; /tmp/ws/bar 'echo cher' & bar=$!; " +
    "/tmp/ws/window one ff4040 300 200 /tmp/ws/one.log & one=$!; until test -e /dev/win/2; do sleep 0.1; done; " +
    "/tmp/ws/window two 4060ff 300 200 /tmp/ws/two.log & two=$!; wait $one; wait $two; kill $bar $cher; wait $cher; true");
  ended.catch(() => {});
  await page.waitForFunction(adapter => adapter ? !document.querySelector("#gpu-display").parentElement.hidden && __dolly.gpu.stats?.frames > 10
    : __dolly.transport.graphicsActive() && Number(document.documentElement.dataset.frameSequence) > 10, adapter, { timeout: 60_000, polling: 100 });
  const size = () => page.evaluate(adapter => adapter ? [__dolly.gpu.width, __dolly.gpu.height]
    : [document.querySelector("#display").width, document.querySelector("#display").height], adapter);
  const at = (x, y) => page.evaluate(([x, y, adapter]) => {
    const canvas = document.querySelector(adapter ? "#gpu-display" : "#display");
    const bounds = (adapter ? canvas.parentElement : canvas).getBoundingClientRect();
    const { width, height } = adapter ? __dolly.gpu : canvas, scale = Math.min(bounds.width / width, bounds.height / height);
    return [bounds.left + (bounds.width - width * scale) / 2 + x * scale, bounds.top + (bounds.height - height * scale) / 2 + y * scale];
  }, [x, y, adapter]);
  const colour = async (x, y) => {
    const [left, top] = await at(x, y);
    const png = (await page.screenshot({ clip: { x: left, y: top, width: 1, height: 1 } })).toString("base64");
    return page.evaluate(async png => {
      const image = new Image();
      image.src = `data:image/png;base64,${png}`;
      await image.decode();
      const context = Object.assign(document.createElement("canvas"), { width: 1, height: 1 }).getContext("2d");
      context.drawImage(image, 0, 0);
      return [...context.getImageData(0, 0, 1, 1).data.subarray(0, 3)];
    }, png);
  };
  const close = (a, b) => a.every((value, index) => Math.abs(value - b[index]) <= 24);
  const red = [0xff, 0x40, 0x40], blue = [0x40, 0x60, 0xff], dark = [0x26, 0x26, 0x26];
  const shows = async (x, y, expected, what) => {
    for (let tried = 0; !close(await colour(x, y), expected); tried++) {
      assert.ok(tried < 50, `${what}: (${x}, ${y}) shows ${await colour(x, y)}`);
      await sleep(100);
    }
  };
  const [width, height] = await size();
  // The bar across the top, window one filling the rest: no decorations.
  await shows(width - 4, 4, dark, "the bar");
  await shows(4, 26, red, "window one below the bar");
  await shows(width - 4, height - 4, red, "window one to the corner");
  await page.mouse.click(...await at(width / 2, height / 2));
  // Window two opened on workspace 2: shown by F2, the bar still there; F1 back.
  await page.keyboard.press("F2");
  await shows(width / 2, height / 2, blue, "workspace 2");
  await shows(width - 4, 4, dark, "the bar on workspace 2");
  await page.keyboard.press("F1");
  await shows(width / 2, height / 2, red, "workspace 1");
  // Spammed, the switches end on the last key pressed.
  for (let i = 0; i < 20; i++) await page.keyboard.press(i % 2 ? "F1" : "F2");
  await page.keyboard.press("F2");
  await shows(width / 2, height / 2, blue, "workspace 2 after a spam");
  // The leader: the panel of the keys that may follow, on the right; its 2 then 1 switch.
  await page.keyboard.press("Control+;");
  await shows(width - 8, 40, dark, "the keys panel");
  await page.keyboard.press("1");
  await shows(width / 2, height / 2, red, "workspace 1 by the leader");
  await shows(width - 8, 40, red, "the panel gone");
  // The cher group: windowed, the window in the middle (the desktop at its corner); on the left half;
  // full, the screen below the bar again.
  const desktop = [0x1c, 0x1c, 0x1c];
  for (const key of ["Control+;", "c", "t"]) await page.keyboard.press(key);
  await shows(width / 2, height / 2, red, "windowed: the window in the middle");
  await shows(8, height - 8, desktop, "windowed: the desktop at the corner");
  for (const key of ["Control+;", "c", "ArrowLeft"]) await page.keyboard.press(key);
  await shows(width / 4, height / 2, red, "the left half");
  await shows(width * 3 / 4, height / 2, desktop, "the right half empty");
  for (const key of ["Control+;", "c", "f"]) await page.keyboard.press(key);
  await shows(width - 4, height - 4, red, "full again");
  // Keys bound to nothing go to the focused window; bound ones do not.
  await page.keyboard.press("x");
  await page.keyboard.press("Alt+1");
  await sleep(500);
  // The leader's q closes each, and the session ends; then the windows' logs are read.
  await page.keyboard.press("Control+;");
  await page.keyboard.press("q");
  await shows(width / 2, height / 2, desktop, "workspace 1 empty");
  await page.keyboard.press("F2");
  await page.keyboard.press("Control+;");
  await page.keyboard.press("q");
  assert.equal(await ended, 0, await text());
  const delivered = await submit("grep -q 'key x' /tmp/ws/one.log && grep -q 'key 1' /tmp/ws/one.log && " +
    "! grep -q 'key F1' /tmp/ws/one.log && ! grep -q 'key F2' /tmp/ws/two.log && ! grep -q 'key ;' /tmp/ws/one.log");
  if (delivered !== 0) await submit("cat /tmp/ws/one.log /tmp/ws/two.log");
  assert.equal(delivered, 0, await text());
});
