// A nested window space (nest.mojo): under solo, nest runs test/window.c in a space of its own and
// manages it with cher's desk, composed into nest's window on the CPU (no adapter). The inner window's
// colour reaches the page through nest and solo; a key reaches it through solo, nest's window and
// nest's desk; nest ended, its space closes and the inner window is told CLOSE (its log's frames).
// Usage: [DOLLY_BROWSER=firefox] node demos/cher/test/nest-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { workbench } from "../../../test/browser.mjs";
import { buildManagers, fetchManagers, managerFixtures, managerPackages } from "./managers.mjs";

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const fixtures = { ...managerFixtures, "win.h": "demos/cher/win.h", "window.c": "demos/cher/test/window.c" };
const red = [255, 32, 32];

for (const browser of browsers) await demoTest("nest", { image: "system", server: { fixtures }, browser, timeout: 600_000 },
  async ({ server, open }) => {
  const { page, submit, text } = await open({ ...await workbench(["gpu", "clipboard"], managerPackages),
    policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
  const get = (name, path) => `curl -fsS ${server.origin}/fixture/${name} -o ${path}`;
  assert.equal(await submit(`${fetchManagers(server.origin)} && mkdir -p /tmp/ws/test && ${get("win.h", "/tmp/ws/win.h")} && ` +
    `${get("window.c", "/tmp/ws/test/window.c")}`), 0, await text());
  assert.equal(await submit(`${buildManagers(["solo", "nest"])} && cc /tmp/ws/test/window.c -o /tmp/ws/window`), 0, await text());
  const ended = submit("export DOLLY_WINDOWS=/dev/win; /tmp/ws/solo & solo=$!; " +
    "/tmp/ws/nest '/tmp/ws/window inner ff2020 300 200 /tmp/ws/inner.log' & nest=$!; " +
    "until grep -q '^key' /tmp/ws/inner.log 2> /dev/null; do sleep 0.2; done; kill $nest; wait $nest; " +
    "until grep -q '^frames' /tmp/ws/inner.log; do sleep 0.2; done; kill $solo; wait $solo; cat /tmp/ws/inner.log");
  ended.catch(() => {});
  // The inner window's red on the page: its 300 by 200 pixels, framed by nest's desk.
  const reds = async () => {
    const { left, top, width, height } = await page.evaluate(() => document.querySelector("#display").getBoundingClientRect().toJSON());
    const png = (await page.screenshot({ clip: { x: left, y: top, width, height } })).toString("base64");
    return page.evaluate(async ([png, colour]) => {
      const image = new Image();
      image.src = `data:image/png;base64,${png}`;
      await image.decode();
      const context = Object.assign(document.createElement("canvas"), { width: image.width, height: image.height }).getContext("2d");
      context.drawImage(image, 0, 0);
      const { data } = context.getImageData(0, 0, image.width, image.height);
      let count = 0;
      for (let at = 0; at < data.length; at += 4) if (colour.every((value, channel) => Math.abs(data[at + channel] - value) < 12)) count++;
      return count;
    }, [png, red]);
  };
  let seen = 0;
  for (const deadline = Date.now() + 120_000; (seen = await reds()) < 20_000;) {
    assert.ok(Date.now() < deadline, `the inner window not on the page: ${seen} of its pixels`);
    await sleep(500);
  }
  await page.keyboard.press("KeyA");
  assert.equal(await ended, 0, await text());
  const log = await text();
  assert.match(log, /^key a$/m);
  assert.match(log, /^frames \d+$/m);
  console.log(`nest, ${browser}: the inner window's ${seen} pixels on the page; ${log.match(/^frames \d+$/m)[0]}`);
});
