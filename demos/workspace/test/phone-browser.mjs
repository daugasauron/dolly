// The workspace on a phone, by finger: a message written as a phone's keyboard writes it, sent with Send;
// the program the agent opens has the screen, and the bar's tabs go to the conversation and back.
// Usage: node demos/workspace/test/phone-browser.mjs [chromium|firefox ...]; WORKSPACE_SHOTS=DIR keeps pictures
import { browserTest, phone, phoneContext } from "../../../test/browser.mjs";
import { firstFrame, frameBox, share, until } from "../../landing/test/landing.mjs";
import { agentReady, noteGone, scriptedModel, windowNamed, windows, windowsWhen, workspaceWith } from "./workspace.mjs";

const model = await scriptedModel([{ says: "show my files", answer: "Your files are open.", calls: [["open_program", { name: "adele" }]] }]);
await browserTest("the workspace on a phone", { image: "workspace", timeout: 240_000 }, async ({ name, server, open }) => {
  model.pageOrigin = server.origin;
  const before = model.turns.length, { page } = await open({ prompt: null, context: phoneContext(name), ...await workspaceWith(model) });
  const shot = async step => { if (process.env.WORKSPACE_SHOTS) await page.screenshot({ path: `${process.env.WORKSPACE_SHOTS}/${name}-${step}.png` }); };
  try {
    await firstFrame(page);
    await agentReady(page);
    const fingers = await phone(name, page);
    // A point from the lower right corner of the agent's window, in the page's pixels; and the whole of Send, whose
    // border turns yellow once there is a message to send.
    const corner = async (right, bottom) => {
      const agent = await windowNamed(page, "Agent"), box = await frameBox(page);
      return { box, point: [box.x + (agent.x + agent.width) * box.scale - right, box.y + (agent.y + agent.height) * box.scale - bottom] };
    };
    await fingers.tap((await corner(200, 60)).point);
    // The page's row of keys comes with the keyboard, and the window is shorter then.
    await until("the page's keys", () => page.locator("#buttons button", { hasText: "Keyboard" }).isVisible());
    if (!await page.evaluate(() => document.activeElement?.matches("textarea, input"))) await fingers.press("Keyboard");
    await fingers.insert("Please show my files");
    let send;
    await until("Send lit", async () => {
      const { box, point } = await corner(48, 41), half = Math.round(21 / box.scale);
      send = point;
      const button = { x: Math.round((point[0] - box.x) / box.scale) - half, y: Math.round((point[1] - box.y) / box.scale) - half, width: 2 * half, height: 2 * half };
      return await share(page, button, [122, 108, 57]) > 0.06;
    });
    await shot("written");
    await noteGone(page);
    await fingers.tap(send);
    const opened = await windowNamed(page, "adele"), since = Date.now();
    await windowsWhen(page, "adele focused, the size of the agent's window", open => {
      const [program, agent] = ["adele", "Agent"].map(name => open.find(window => window.name === name));
      return ["focused", "full"].every(flag => program?.flags.includes(flag)) && program.width === agent?.width && program.height === agent.height;
    });
    console.log(`${name}: adele, first ${opened.width}x${opened.height}, had the screen after ${Date.now() - since} ms`);
    await until("the agent's answer", () => model.turns.length >= before + 2, 120_000);
    const { box } = await corner(0, 0);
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
