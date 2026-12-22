// The workspace on a phone, by finger: a message written as a phone's keyboard writes it, sent with Send;
// the program the agent opens has the screen, and the bar's tabs go to the conversation and back.
// Usage: node demos/workspace/test/phone-browser.mjs [chromium|firefox ...]; WORKSPACE_SHOTS=DIR keeps pictures
import assert from "node:assert/strict";
import { browserTest, phone, phoneContext } from "../../../test/browser.mjs";
import { firstFrame, frameBox, share, until } from "../../landing/test/landing.mjs";
import { agentReady, scriptedModel, windowNamed, windows, workspaceWith } from "./workspace.mjs";

const model = await scriptedModel([{ says: "show my files", answer: "Your files are open.", calls: [["open_program", { name: "adele" }]] }]);
await browserTest("the workspace on a phone", { image: "workspace", timeout: 240_000 }, async ({ name, server, open }) => {
  model.pageOrigin = server.origin;
  const before = model.turns.length, { page } = await open({ prompt: null, context: phoneContext(name), ...await workspaceWith(model) });
  const shot = async step => { if (process.env.WORKSPACE_SHOTS) await page.screenshot({ path: `${process.env.WORKSPACE_SHOTS}/${name}-${step}.png` }); };
  try {
    await firstFrame(page);
    await agentReady(page);
    const fingers = await phone(name, page), agent = await windowNamed(page, "Agent"), box = await frameBox(page);
    // A point from the window's lower right corner, in the page's pixels.
    const corner = (right, bottom) => [box.x + (agent.x + agent.width) * box.scale - right, box.y + (agent.y + agent.height) * box.scale - bottom];
    await fingers.tap(corner(200, 60));
    await fingers.insert("Please show my files");
    const send = corner(40, 35), pixels = Math.round(14 / box.scale);
    const button = { x: Math.round((send[0] - box.x) / box.scale) - pixels, y: Math.round((send[1] - box.y) / box.scale) - pixels, width: 2 * pixels, height: 2 * pixels };
    await shot("written");
    await until("Send lit", async () => await share(page, button, [122, 108, 57]) > 0.01);
    await fingers.tap(send);
    await until("the agent's answer", () => model.turns.length >= before + 2, 120_000);
    const program = await windowNamed(page, "adele");
    assert.ok(program.flags.includes("focused") && program.width === agent.width && program.height === agent.height, JSON.stringify(program));
    await shot("program");
    const focused = async () => (await windows(page)).find(window => window.flags.includes("focused"))?.name;
    for (const [tab, x] of [["Agent", 24], ["adele", 80]]) {
      await fingers.tap([box.x + x, box.y + 20]);
      await until(`${tab} by its tab`, async () => await focused() === tab);
      await shot(`tab-${tab}`);
    }
  } catch (error) {
    await shot("failed");
    throw error;
  }
});
model.close();
