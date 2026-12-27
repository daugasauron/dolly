// whitney on gpu@0, on the real card: surface.c shows another program's window through
// whitney_image_surface, the change of its picture, and its own rows again once the surface is let go.
// Usage: node demos/whitney/test/whitney-gpu-browser.mjs
import assert from "node:assert/strict";
import { demoTest } from "../../browser.mjs";
import { shownColor } from "../../../test/browser.mjs";
import { until, windowSession } from "../../cher/test/windows.mjs";

await demoTest("whitney shows a surface", { image: "system", webgpu: "window", timeout: 300_000,
  server: { fixtures: { "surface.c": "demos/whitney/test/surface.c" } } }, async ({ server, open }) => {
  const { page, submit, text } = await open(await windowSession(server, ["max", "whitney"]));
  assert.equal(await submit(`curl -fsS ${server.origin}/fixture/surface.c -o /tmp/surface.c && ` +
    "cc -O2 /tmp/surface.c -lwhitney -ltina -lmojo-rt -lmojo-gpu -lm -o /tmp/surface"), 0, await text());
  const ended = submit("export DOLLY_WINDOWS=/dev/win; solo & solo=$!; /tmp/surface; s=$?; kill $solo; wait $solo; test $s = 0");
  ended.catch(() => {});
  const shows = colour => until(`the image in ${colour}`, async () => (await shownColor(page, 640, 400))
    .every((value, index) => Math.abs(value - colour[index]) <= 8), 60_000);
  await shows([0xe0, 0x20, 0x20]);
  await page.keyboard.press("n");
  await shows([0x20, 0x20, 0xe0]);
  await page.keyboard.press("0");
  await shows([0x20, 0xe0, 0x20]);
  await page.keyboard.press("q");
  assert.equal(await ended, 0, await text());
});
