// The managers on gpu@0 with a real adapter. Under cher, window.c's frame file is composed on the GPU
// beside a window that draws on the GPU into its own buffer and names it (its surface: imgui-whitney),
// which cher imports; so is Ladybird's on whitney, a page of one colour, its image the right way
// round. Under solo a surface is presented. A window whose import failed would be black, its frame file
// empty. A click in the surface's window reaches it. What does not depend on where the frames are
// drawn: cher-browser.mjs.
// Usage: [DOLLY_BROWSER=firefox] node demos/cher/test/cher-gpu-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { shownColor } from "../../../test/browser.mjs";
import { buildWindow, opened, until, windowFixture, windowSession } from "./windows.mjs";

// Screenshots show gpu@0's canvas in Firefox only without its present without readback (gpu-desktop.mjs).
const launch = { chromium: [], firefox: { "dom.webgpu.allow-present-without-readback": false } };
// ImGui's clear colour (demos/whitney/imgui/main.cpp), and in its window its "Demo Window" checkbox and
// two points: one its demo window covers at first, one nothing covers.
const clear = [38, 38, 38], checkbox = [77, 113], covered = [900, 400], open = [30, 600];
// Where cher opens the first window and the second (desk.mojo).
const first = [40, 64], second = [72, 96];

for (const browser of browsers) await demoTest("cher on the GPU", { image: "system", server: { fixtures: windowFixture }, webgpu: "window", browser,
  launch: launch[browser], timeout: 300_000 }, async ({ server, open: openImage }) => {
  const { page, submit, text } = await openImage({ ...await windowSession(server, ["imgui-whitney", "ladybird-whitney", "whitney-fonts"], ["dso", "threads"]),
    viewport: { width: 1600, height: 1000 } });
  assert.equal(await submit(`${buildWindow(server)} && mkdir -p /tmp/home/.config/cher && echo 'F10 close' > /tmp/home/.config/cher/keys && ` +
    "echo '<!DOCTYPE html><title>page</title><body style=\"background: #e02020\">' > /tmp/page.html"), 0, await text());
  // A point of gpu@0's surface on the page, and whether it shows a colour.
  const at = (x, y) => page.evaluate(([x, y]) => {
    const bounds = document.querySelector("#gpu-display").parentElement.getBoundingClientRect();
    const { width, height } = __dolly.gpu, scale = Math.min(bounds.width / width, bounds.height / height);
    return [bounds.left + (bounds.width - width * scale) / 2 + x * scale, bounds.top + (bounds.height - height * scale) / 2 + y * scale];
  }, [x, y]);
  const near = async ([x, y], colour) => (await shownColor(page, ...await at(x, y))).every((value, index) => Math.abs(value - colour[index]) <= 8);
  // A session's script begun, and its frames on the GPU's canvas.
  const begun = async script => {
    const before = await page.evaluate(() => __dolly.gpu?.stats?.frames ?? 0);
    const ended = submit(`export DOLLY_WINDOWS=/dev/win; ${script}`);
    ended.catch(() => {});
    await page.waitForFunction(before => !document.querySelector("#gpu-display").parentElement.hidden && __dolly.gpu.stats?.frames > before,
      before, { timeout: 60_000, polling: 50 });
    return { ended };  // In an object: awaiting begun() does not await the script.
  };
  const cher = "HOME=/tmp/home cher & m=$!";
  const imgui = async (corner, manager) => {
    const point = ([x, y]) => [corner[0] + x, corner[1] + y];
    await until(`ImGui's surface under ${manager}`, async () => await near(point(open), clear) && !await near(point(covered), clear), 60_000);
    await page.mouse.click(...await at(...point(checkbox)));
    await until(`ImGui's demo window closed by a click under ${manager}`, () => near(point(covered), clear));
  };

  let { ended } = await begun(`${cher}; /tmp/ws/window one ff4040 480 320 /tmp/ws/one.log & one=$!; ${opened(1)}; ` +
    "imgui-whitney & i=$!; wait $i; kill $one $m; wait $m; true");
  await until("window one composed", () => near([first[0] + 10, first[1] + 100], [0xff, 0x40, 0x40]));
  await imgui(second, "cher");
  await page.keyboard.press("F10");
  assert.equal(await ended, 0, await text());

  ({ ended } = await begun(`${cher}; HOME=/tmp/lb ladybird file:///tmp/page.html > /tmp/ladybird.out 2>&1 & l=$!; ${opened(1)}; ${opened(0)}; ` +
    "kill $l $m; wait $m; true"));
  await until("Ladybird's page", () => near([first[0] + 300, first[1] + 300], [0xe0, 0x20, 0x20]), 60_000);
  await page.keyboard.press("F10");
  assert.equal(await ended, 0, await text());

  // Nothing under solo closes a window: the page goes with it.
  await begun("solo & imgui-whitney");
  await imgui([0, 0], "solo");
});
