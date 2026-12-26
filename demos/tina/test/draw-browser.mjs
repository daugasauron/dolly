// tina's examples in Dolly, as the man page says: tina-mojo installed, each program copied, built and run: its yellow shape
// is on the page, and Ctrl+C ends it. On gpu@0 with a real adapter.
// Usage: [DOLLY_BROWSER=firefox] node demos/tina/test/draw-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";

for (const browser of browsers) await demoTest("tina's examples", { image: "default", browser, webgpu: "window", timeout: 600_000 }, async ({ open }) => {
  const { page, run, start } = await open();
  await run("amy install tina-mojo > /tmp/amy.log 2>&1");
  for (const name of ["triangle", "knot", "lantern"]) {
    await run(`cp /usr/share/tina/${name}.mojo . && mojo build ${name}.mojo`);
    const program = start(`./${name}`);
    // The whole picture's light, yellow at every turn but for the moments the triangle is seen from its edge.
    await page.waitForFunction(() => {
      const picture = new OffscreenCanvas(64, 40).getContext("2d"), display = document.querySelector("#gpu-display");
      if (!display?.width) return false;
      picture.drawImage(display, 0, 0, 64, 40);
      const light = [0, 0, 0];
      picture.getImageData(0, 0, 64, 40).data.forEach((value, i) => { if (i % 4 < 3) light[i % 4] += value / (64 * 40); });
      return light[0] > 5 && light[0] > light[1] && light[1] > light[2];
    });
    await page.keyboard.press("Control+c");
    await program.done;
    assert.equal(program.status, 130);
  }
});
