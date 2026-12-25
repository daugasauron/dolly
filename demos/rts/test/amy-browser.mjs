// Seven Kingdoms, installed alone into a default session (amy-cases.json): its main menu, in its
// colours, is drawn on the page, and Quit there ends it. While it runs, the keys are the game's, not the shell's.
import assert from "node:assert/strict";
import { amyCases } from "../../../test/amy-sessions.mjs";
import { waitForDisplay } from "../../../test/browser.mjs";
import { framePoint } from "../../browser.mjs";

await amyCases(new URL("./amy-cases.json", import.meta.url), {
  "seven-kingdoms": async ({ page, submit }) => {
    const running = submit("seven-kingdoms -win");
    running.catch(() => {});
    await waitForDisplay(page, () => {
      const { width, height } = displaySnapshot;
      const pixels = new Uint32Array(displaySnapshot.getContext("2d").getImageData(0, 0, width, height).data.buffer);
      return width === 800 && height === 600 && new Set(pixels).size > 100;
    }, null, { timeout: 120_000 });
    await page.mouse.click(...await framePoint(page, 420, 512));
    assert.equal(await running, 0);
  },
});
