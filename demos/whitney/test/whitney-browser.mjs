// whitney from C and C++ in a session, under solo on the CPU path. c-window.c, compiled there against
// the whitney package (libwhitney.a, its Mojo's C ABI): the clipboard, a fill, a triangle, a textured
// quad's squares and a line of text on the page, an image resized and released, and `q` ends it. Then
// imgui-whitney, Dear ImGui on whitney (imgui/): its windows drawn as aretha's triangles (the clear
// colour, the focused window's title bar), and a click on the "Demo Window" checkbox, through solo and
// the window's records, closes ImGui's demo window (the clear colour where it was).
// Usage: [DOLLY_BROWSER=firefox] node demos/whitney/test/whitney-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { click, drawing, frames, pixels, until, windowSession } from "../../cher/test/windows.mjs";

// c-window's fill, the texture's two squares and the text.
const drawn = [[0x1c, 0x3a, 0x5c], [0x2f, 0x3a, 0xd4], [0x5c, 0xd4, 0x2f], [0x5c, 0xd4, 0xf2]];
// ImGui's dark style in Dolly's yellow over the example's clear colour, the terminal's ground.
const clear = [38, 38, 38], title = [116, 102, 44];
// The "Demo Window" checkbox in the example's window, the window at the page's 1280 by 800.
const checkbox = [77, 113];

for (const browser of browsers) await demoTest("whitney", { image: "system", server: { fixtures: { "c-window.c": "demos/whitney/test/c-window.c" } },
  browser, timeout: 300_000 }, async ({ server, open }) => {
  const { page, submit, text } = await open(await windowSession(server, ["max", "whitney", "imgui-whitney", "whitney-fonts"]));
  assert.equal(await submit(`curl -fsS ${server.origin}/fixture/c-window.c -o /tmp/c-window.c && ` +
    "cc -O2 /tmp/c-window.c -lwhitney -ltina -lmojo-rt -lmojo-gpu -lm -o /tmp/c-window"), 0, await text());
  let ended = submit("export DOLLY_WINDOWS=/dev/win; solo & solo=$!; /tmp/c-window; s=$?; kill $solo; wait $solo; test $s = 0");
  ended.catch(() => {});
  await until("c-window's fill, squares and text", async () => (await pixels(page, drawn)).every(count => count > 20), 60_000);
  await page.keyboard.press("q");
  assert.equal(await ended, 0, await text());

  const before = await frames(page);
  ended = submit("solo & imgui-whitney");
  ended.catch(() => {});  // Nothing there closes a window: the page goes with it.
  await drawing(page, before + 28);
  let shown;
  await until("ImGui's windows", async () => (shown = await pixels(page, [clear, title]))[0] > 10_000 && shown[1] > 300, 60_000);
  // The demo window, some 550 by 680 pixels, closed.
  await click(page, ...checkbox);
  await until("the demo window closed", async () => (await pixels(page, [clear]))[0] > shown[0] + 200_000);
});
