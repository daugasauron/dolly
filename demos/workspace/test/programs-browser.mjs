// The workspace's first minute and the agent's hands, driven by a scripted model: the page opens on
// the agent's window alone; asked for a spreadsheet, the agent finds, installs and opens it beside
// itself, looks at it, types into it and closes it, and its own window fills the screen again.
// Usage: node demos/workspace/test/programs-browser.mjs [chromium|firefox ...]; WORKSPACE_SHOTS=DIR
// keeps a picture of each step.
import assert from "node:assert/strict";
import { writeFileSync } from "node:fs";
import { browserTest } from "../../../test/browser.mjs";
import { firstFrame, seconds, until } from "../../landing/test/landing.mjs";
import { ask, scriptedModel, windowNamed, windows, workspaceWith } from "./workspace.mjs";

const id = results => results.join("\n").match(/open, window (\d+)/)[1];
const model = await scriptedModel([
  { says: "calculator", answer: "The calculator is open beside us.", calls: [
    ["find_program", { query: "calculator" }],
    ["open_program", { name: "galculator" }],
    results => ["look_at_window", { id: id(results) }],
    results => ["use_window", { id: id(results), steps: [{ text: "6*7" }, { key: "Enter" }] }]] },
  { says: "close it", answer: "Closed.", calls: [["windows", { action: "list" }],
    results => ["windows", { action: "close", id: results[0].match(/^(\d+): galculator/m)[1] }]] },
]);
const shots = process.env.WORKSPACE_SHOTS;

await browserTest("the workspace's agent opens programs", { image: "workspace", timeout: 600_000 }, async ({ name, server, open }) => {
  model.pageOrigin = server.origin;
  const started = Date.now();
  const { page } = await open({ prompt: null, context: { viewport: { width: 1280, height: 800 } }, ...await workspaceWith(model) });
  const shot = async step => { if (shots) await page.screenshot({ path: `${shots}/${name}-${step}.png` }); };
  await firstFrame(page);
  const agent = await windowNamed(page, "Agent");
  console.log(`first window after ${seconds(Date.now() - started)} s`);
  assert.deepEqual((await windows(page)).map(window => window.name), ["Agent"]);
  assert.ok(agent.flags.includes("full") && agent.flags.includes("focused"), JSON.stringify(agent));
  await until("Pi ready", async () => { await shot("first"); return true; });
  const asked = Date.now();
  const results = await ask(page, model, "I need a calculator");
  console.log(`opened, seen and used in ${seconds(Date.now() - asked)} s\n${results.join("\n")}`);
  assert.match(results[0], /^galculator \(Galculator, Office\): .*MB to fetch; opens a window/m);
  const [left, right] = [await windowNamed(page, "Agent"), await windowNamed(page, "galculator")];
  assert.ok(left.x === 0 && Math.abs(right.x - 640) <= 4 && Math.abs(left.width - 640) <= 4 && right.workspace === 1, JSON.stringify([left, right]));
  const pictures = model.turns.at(-1).images;
  assert.equal(pictures.length, 2);
  if (shots) pictures.forEach((url, index) => writeFileSync(`${shots}/${name}-look-${index}.png`, Buffer.from(url.split(",")[1], "base64")));
  await shot("beside");
  await page.mouse.click(200, 400);
  await ask(page, model, "close it");
  await until("the agent alone and whole", async () => {
    const open = await windows(page);
    return open.length === 1 && open[0].flags.includes("full");
  });
  await shot("closed");
});
model.close();
