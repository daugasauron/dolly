// The workspace's first minute and the agent's hands, driven by a scripted model: the page opens on
// the agent's window alone; asked for an editor, the agent finds, installs and opens it beside
// itself on a file, looks at it, types into it and saves (the file then holds what was typed), and closes
// it, and its own window fills the screen again.
// Usage: node demos/workspace/test/programs-browser.mjs [chromium|firefox ...]; WORKSPACE_SHOTS=DIR
// keeps a picture of each step.
import assert from "node:assert/strict";
import { writeFileSync } from "node:fs";
import { browserTest } from "../../../test/browser.mjs";
import { firstFrame, seconds, shell } from "../../landing/test/landing.mjs";
import { agentReady, ask, clickField, scriptedModel, windowNamed, windowsWhen, workspaceWith } from "./workspace.mjs";

const id = results => results.join("\n").match(/open, window (\d+)/)[1];
const model = await scriptedModel([
  { says: "edit my note", answer: "Your note is open beside us.", calls: [
    ["write", { path: "/workspace/my note.txt", content: "bread\n" }],
    ["find_program", { query: "text editor" }],
    ["open_program", { name: "mousepad", file: "my note.txt" }],
    results => ["look_at_window", { id: id(results), program: "Mousepad" }],
    results => ["use_window", { id: id(results), program: "Mousepad", steps: [{ text: "milk (2), it's \"fresh\"\n" }, { key: "C-s" }] }]] },
  { says: "close it", answer: "Closed.", calls: [["windows", { action: "list" }],
    results => ["windows", { action: "close", id: results[0].match(/^(\d+): Mousepad/m)[1] }]] },
]);
const shots = process.env.WORKSPACE_SHOTS;

await browserTest("the workspace's agent opens programs", { image: "workspace", timeout: 600_000 }, async ({ name, server, open }) => {
  model.pageOrigin = server.origin;
  const started = Date.now();
  const { page } = await open({ prompt: null, context: { viewport: { width: 1280, height: 800 } }, ...await workspaceWith(model) });
  const shot = async step => { if (shots) await page.screenshot({ path: `${shots}/${name}-${step}.png` }); };
  await firstFrame(page);
  await windowNamed(page, "Agent");
  console.log(`first window after ${seconds(Date.now() - started)} s`);
  const alone = open => open.length === 1 && open[0].name === "Agent" && open[0].width === 1280 && ["full", "focused"].every(flag => open[0].flags.includes(flag));
  await windowsWhen(page, "the agent alone, the whole screen its own", alone);
  await agentReady(page);
  console.log(`ready to type into after ${seconds(Date.now() - started)} s`);
  await shot("first");
  const asked = Date.now();
  const results = await ask(page, model, "I want to edit my note", 120_000);
  console.log(`opened, seen and typed into in ${seconds(Date.now() - asked)} s\n${results.join("\n")}`);
  assert.match(results.join("\n"), /^mousepad \(Mousepad, Tools\): [^-].*MB to fetch; opens a window/m);
  await windowsWhen(page, "the agent's window on the left half, Mousepad's on the right", open => {
    const [left, right] = ["Agent", "Mousepad"].map(name => open.find(window => window.name === name));
    return left?.x === 0 && Math.abs(right?.x - 640) <= 4 && Math.abs(left.width - 640) <= 4 && right.workspace === 1;
  });
  const pictures = model.turns.at(-1).images;
  assert.equal(pictures.length, 2);
  if (shots) pictures.forEach((url, index) => writeFileSync(`${shots}/${name}-look-${index}.png`, Buffer.from(url.split(",")[1], "base64")));
  await shot("beside");
  assert.equal((await shell(page, "cat '/workspace/my note.txt'")).output, "milk (2), it's \"fresh\"\nbread\n");
  await clickField(page);
  await ask(page, model, "close it");
  await windowsWhen(page, "the agent alone and whole again", alone, 60_000);
  await shot("closed");
});
model.close();
