// Seven Kingdoms, installed alone into a default session (amy-cases.json): its main menu, in its
// colours, is drawn on the page.
import assert from "node:assert/strict";
import { amyCases } from "../../../test/amy-sessions.mjs";
import { waitForDisplay } from "../../../test/browser.mjs";

await amyCases(new URL("./amy-cases.json", import.meta.url), {
  "seven-kingdoms": async ({ page, submit }) => {
    assert.equal(await submit("seven-kingdoms -win & game=$!"), 0);
    await waitForDisplay(page, () => {
      const { width, height } = displaySnapshot;
      const pixels = new Uint32Array(displaySnapshot.getContext("2d").getImageData(0, 0, width, height).data.buffer);
      return width === 800 && height === 600 && new Set(pixels).size > 100;
    }, null, { timeout: 120_000 });
    assert.equal(await submit("kill $game; wait $game; true"), 0);
  },
});
