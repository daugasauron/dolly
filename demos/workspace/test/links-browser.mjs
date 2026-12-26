// The links in the agent's answer, by mouse on a PC and by finger on a phone: a web address is offered in the page's
// note, which names the whole of it, and the note's click opens it in a new tab; a file opens beside the conversation.
// Usage: node demos/workspace/test/links-browser.mjs [chromium|firefox ...]; WORKSPACE_SHOTS=DIR keeps pictures
import assert from "node:assert/strict";
import { browserTest, phone, phoneContext } from "../../../test/browser.mjs";
import { firstFrame, frameBox, until } from "../../landing/test/landing.mjs";
import { agentReady, ask, noteGone, scriptedModel, windowNamed, workspaceWith } from "./workspace.mjs";

const address = "https://links.example/guide?part=2";
const links = [`[the guide](${address})`, "[notes.txt](notes.txt)"];

// The links' middles in the frame, from the top: the runs of rows in the conversation with the accent's underline.
const underlined = (page, area) => page.evaluate(async ([x, y, width, height]) => {
  const canvas = document.createElement("canvas"), frame = document.querySelector("#display");
  Object.assign(canvas, { width, height });
  const context = canvas.getContext("2d");
  context.drawImage(frame, x, y, width, height, 0, 0, width, height);
  const { data } = context.getImageData(0, 0, width, height), found = [];
  for (let row = 0; row < height; row++) {
    let run = 0;
    for (let column = 0; column <= width; column++) {
      const at = (row * width + column) * 4;
      if (column < width && data[at] > 100 && data[at + 1] > 90 && data[at + 2] < data[at] - 30) run++;
      else {
        if (run > 40 && run < 300 && !(found.at(-1)?.[1] > y + row - 12)) found.push([x + column - run / 2, y + row - 6]);
        run = 0;
      }
    }
  }
  return found;
}, [area.x, area.y, area.width, area.height].map(Math.round));

for (const kind of ["PC", "phone"]) await browserTest(`the workspace's links on a ${kind}`, { image: "workspace", timeout: 300_000 }, async ({ name: browser, server, open }) => {
  const model = await scriptedModel([{ says: "guide", answer: `Read ${links[0]} first.\n\nMy notes are in ${links[1]}.`,
    calls: [["write", { path: "/workspace/notes.txt", content: "the notes\n" }]] }]);
  model.pageOrigin = server.origin;
  let shot = () => {};
  try {
    const { page } = await open({ prompt: null, ...kind === "phone" ? { context: phoneContext(browser) } : { viewport: { width: 1280, height: 900 } }, ...await workspaceWith(model) });
    shot = async step => { if (process.env.WORKSPACE_SHOTS) await page.screenshot({ path: `${process.env.WORKSPACE_SHOTS}/${browser}-${kind}-links-${step}.png` }); };
    await page.context().route("https://links.example/**", route => route.fulfill({ contentType: "text/plain", body: "the guide" }));
    await firstFrame(page);
    await agentReady(page);
    const fingers = kind === "phone" ? await phone(browser, page) : null;
    const press = point => fingers ? fingers.tap(point) : page.mouse.click(...point);
    await ask(page, model, "Is there a guide?");
    await noteGone(page);
    // Where the links are on the page: a phone's first tap brings the row of keys, and the window is shorter then.
    const shown = async () => {
      const agent = await windowNamed(page, "Agent"), box = await frameBox(page), list = agent.width > 900 ? 272 : 0;
      return (await underlined(page, { x: agent.x + list, y: agent.y + 80, width: agent.width - list, height: agent.height - 180 }))
        .map(([x, y]) => [box.x + x * box.scale, box.y + y * box.scale]);
    };
    const link = async at => {
      let found = [];
      await until("both links", async () => (found = await shown()).length === 2);
      return found[at];
    };
    await press(await link(0));
    const offer = page.locator("#href-offer a");
    await offer.waitFor({ timeout: 15_000 });
    await shot("offered");
    assert.match(await page.locator("#href-offer").innerText(), /links\.example[^]*https:\/\/links\.example\/guide\?part=2/);
    assert.equal(page.context().pages().length, 1, "no tab before the note's click");
    await page.waitForTimeout(1500);
    const { x, y, width, height } = await offer.boundingBox();
    const opened = page.context().waitForEvent("page", { timeout: 15_000 });
    // Firefox's fingers here are the program's only (phone()): the page's own link takes a click.
    if (fingers && !fingers.cdp) await offer.click();
    else await press([x + width / 2, y + height / 2]);
    const tab = await opened;
    await tab.waitForURL(address);
    await tab.close();
    await page.bringToFront();
    await press(await link(1));
    await until("the file in place of the conversation", async () => (await shown()).length < 2);
    await shot("file");
  } catch (error) {
    await shot("failed");
    throw error;
  } finally {
    model.close();
  }
});
