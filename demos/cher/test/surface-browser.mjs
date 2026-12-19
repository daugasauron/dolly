// Shared GPU surfaces on a real adapter: surface-window draws its window on the GPU into its own
// buffer and names it (`surface HANDLE`); under cher the window is composed from that buffer,
// imported, and under solo it is presented from it. Each time its frames reach the page (its
// background's colour, which changes every frame, where the window is; a window whose import failed
// would be black, its empty frame file) and its frames go on to their end (FRAME after each).
// Usage: [DOLLY_BROWSER=firefox] node demos/cher/test/surface-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { workbench } from "../../../test/browser.mjs";
import { buildManagers, fetchManagers, managerFixtures, managerPackages } from "./managers.mjs";

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const fixtures = { ...managerFixtures, "surface-window.mojo": "demos/cher/test/surface-window.mojo" };
// Screenshots show gpu@0's canvas in Firefox only without its present without readback.
const launch = { chromium: [], firefox: { "dom.webgpu.allow-present-without-readback": false } };
const size = { width: 480, height: 320 };
// Where each manager shows the window: cher cascaded from (40, 62); solo the screen at its size.
const centre = { cher: [40 + size.width / 2, 62 + size.height / 2], solo: [size.width / 2, size.height / 2] };

for (const browser of browsers) await demoTest("shared surfaces", { image: "system", server: { fixtures }, webgpu: "window", browser,
  launch: launch[browser], timeout: 900_000 }, async ({ server, open }) => {
  const { page, submit, text } = await open({ ...await workbench(["aretha", "gpu", "touch", "clipboard"], managerPackages),
    policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
  assert.equal(await submit(`${fetchManagers(server.origin)} && curl -fsS ${server.origin}/fixture/surface-window.mojo -o /tmp/ws/surface-window.mojo`), 0,
    await text());
  assert.equal(await submit(`${buildManagers(["cher", "solo"])} && cd /tmp/ws && mojo build -I aretha -I tina surface-window.mojo -Xlinker tina/tina.o -o surface-window; ` +
    "s=$?; cd /workspace; test $s = 0"), 0, await text());
  // A point of gpu@0's canvas on the page, from the frame's pixels.
  const at = (x, y) => page.evaluate(([x, y]) => {
    const canvas = document.querySelector("#gpu-display"), bounds = canvas.parentElement.getBoundingClientRect();
    const { width, height } = __dolly.gpu, scale = Math.min(bounds.width / width, bounds.height / height);
    return [bounds.left + (bounds.width - width * scale) / 2 + x * scale, bounds.top + (bounds.height - height * scale) / 2 + y * scale];
  }, [x, y]);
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
  for (const manager of ["cher", "solo"]) {
    const before = await page.evaluate(() => __dolly.gpu?.stats?.frames ?? 0);
    const ended = submit(`export DOLLY_WINDOWS=/dev/win; /tmp/ws/${manager} > /tmp/ws/${manager}.out 2>&1 & m=$!; ` +
      `/tmp/ws/surface-window gpu ${size.width} ${size.height} 900 /tmp/ws/${manager}.log; s=$?; kill $m; wait $m; test $s = 0`);
    ended.catch(() => {});
    await page.waitForFunction(before => !document.querySelector("#gpu-display").parentElement.hidden && __dolly.gpu.stats?.frames > before + 30,
      before, { timeout: 120_000, polling: 100 });
    // The background's red, 0x1c and up by the frame, past 0x1c once frames come; green and blue 0x1c.
    let seen = [];
    for (let tried = 0; tried < 60; tried++) {
      seen = await colour(...centre[manager]);
      if (seen[0] > 0x24 && Math.abs(seen[1] - 0x1c) < 6 && Math.abs(seen[2] - 0x1c) < 6) break;
      assert.ok(tried < 59, `${manager}: the window's surface never shown: ${seen}`);
      await sleep(100);
    }
    assert.equal(await ended, 0, await text());
    assert.equal(await submit(`grep '^shown after' /tmp/ws/${manager}.log`), 0, await text());
    console.log(`shared surfaces ${browser} under ${manager}: ${(await text()).match(/shown after [^\n]*/g)?.at(-1) ?? ""}`);
  }
});
