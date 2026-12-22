// The first click on a machine without WebGPU, in a window of 1200x780: the example of the spreadsheet is
// clicked, then the lower half of Send, where the page's note on the GPU has been. GridCraft draws
// with WebGPU and cannot open: the agent is told so and a copy to read, the total in it, is open beside the
// conversation; the workbook itself is made. Usage: node
// demos/workspace/test/first-click-browser.mjs, in each browser (DOLLY_BROWSER=chromium or firefox: that one)
import assert from "node:assert/strict";
import { demoTest } from "../../browser.mjs";
import { browsers } from "../../browsers.mjs";
import { firstFrame, frameBox, share, shell, until } from "../../landing/test/landing.mjs";
import { agentReady, scriptedModel, windowNamed, windows, workspaceWith } from "./workspace.mjs";

for (const browser of browsers) await demoTest("the workspace's first click without WebGPU", { image: "workspace", timeout: 300_000, browser }, async ({ server, open }) => {
  const model = await scriptedModel([{ says: "Put these numbers in a spreadsheet", answer: "Your total is 87.", calls: [
    ["write", { path: "/workspace/numbers.csv", content: "Number\n12\n30\n45\n" }],
    ["install_program", { program: "gridcraft" }],
    ["bash", { command: "cd /workspace && gridcraft-cli run --in numbers.csv --cmd 'cell.set={\"cell\":\"A5\",\"input\":\"=SUM(A2:A4)\"}' --out numbers.xlsx" }],
    ["open_program", { name: "gridcraft", file: "numbers.xlsx" }],
    ["windows", { action: "list" }]] }]);
  model.pageOrigin = server.origin;
  let browserPage;
  try {
    const { page } = await open({ prompt: null, viewport: { width: 1200, height: 780 }, ...await workspaceWith(model) });
    browserPage = page;
    await firstFrame(page);
    await agentReady(page);
// "No GPU", with a link to the docs, lies over Send at first.
    const note = page.locator("#gpu-status"), came = Date.now();
    const seen = () => note.evaluateAll(notes => notes.some(note => note.checkVisibility({ visibilityProperty: true, opacityProperty: true })));
    await until("the note on the GPU", seen);
    await until("that note gone", async () => !await seen());
    console.log(`${browser}: the note over Send gone ${((Date.now() - came) / 1000).toFixed(1)} s after the field came`);
    const { x, y, width, height } = await windowNamed(page, "Agent"), box = await frameBox(page);
    assert.deepEqual([width, height, box.scale], [1200, 750, 1]);
    // Pi GPUI's own places in a window of this size: the second example, and Send's button, 28 pixels high.
    const send = [box.x + x + width - 77, box.y + y + height - 35];
    await page.mouse.click(box.x + x + 736, box.y + y + 388);
    // Its border turns yellow once there is a message to send.
    const button = { x: Math.round(send[0] - box.x) - 14, y: Math.round(send[1] - box.y) - 14, width: 28, height: 28 };
    await until("Send lit", async () => await share(page, button, [122, 108, 57]) > 0.01);
    assert.equal(await page.evaluate(([x, y]) => document.elementFromPoint(x, y)?.id, [send[0], send[1] + 9]), "display");
    await page.mouse.click(send[0], send[1] + 9);
    await until("the agent's answer", () => model.turns.length >= 6, 90_000)
      .catch(error => { throw new Error(`${error.message}: ${JSON.stringify(model.turns.at(-1)?.results)}`); });
    const results = model.turns.at(-1).results;
    assert.match(results[3], /^gridcraft draws with WebGPU, which this browser does not offer\. A copy to read is open instead in evince, window \d+/);
    assert.match(results[4], /: Evince, /);
    assert.deepEqual((await windows(page)).map(window => window.name).sort(), ["Agent", "Evince"]);
    assert.match((await shell(page, "gridcraft-cli cat /workspace/numbers.xlsx")).output, /\b87\b/);
    if (process.env.WORKSPACE_SHOTS) {
      await page.waitForTimeout(3000);
      await page.screenshot({ path: `${process.env.WORKSPACE_SHOTS}/${browser}-first-click.png` });
    }
  } catch (error) {
    if (process.env.WORKSPACE_SHOTS) await browserPage?.screenshot({ path: `${process.env.WORKSPACE_SHOTS}/${browser}-failed.png` });
    throw error;
  } finally {
    model.close();
  }
});
