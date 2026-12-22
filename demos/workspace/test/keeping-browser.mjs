// A day's work kept: the person saves the session (Ctrl+Shift+S), the tab goes, and the save opens
// again with the conversation that was active on the screen and the project's file in place, with the
// model's server shut and no request made; an older, unrelated conversation is not the one shown. Then
// two tabs of that save: the second to save is told that another tab saved, and refusing keeps the
// first one's work. Usage: node demos/workspace/test/keeping-browser.mjs, in each browser
// (DOLLY_BROWSER=chromium or firefox: that one)
import assert from "node:assert/strict";
import { demoTest } from "../../browser.mjs";
import { browsers } from "../../browsers.mjs";
import { firstFrame, shell, until } from "../../landing/test/landing.mjs";
import { agentReady, agentText, ask, scriptedModel, windowNamed, workspaceWith } from "./workspace.mjs";

const settled = page => page.waitForFunction(() => ["ready", "failed"].includes(document.documentElement.dataset.dollyStatus), null, { timeout: 180_000 });
const saveState = page => page.evaluate(() => document.documentElement.dataset.sessionStatus);

for (const browser of browsers) await demoTest("the workspace kept and opened again", { image: "workspace", webgpu: true, timeout: 900_000, browser }, async ({ server, open }) => {
  const model = await scriptedModel([
    { says: "weather", answer: "CONTROLANSWER: I cannot see the weather from here." },
    { says: "release plan", answer: "PLANANSWER: the plan has three steps.", calls: [
      ["write", { path: "/workspace/plan.md", content: "# Plan\n\n1. Price\n2. Test\n3. Release\n" }]] },
  ]);
  model.pageOrigin = server.origin;
  const name = `day-${Date.now()}`;
  const { page } = await open({ prompt: null, ...await workspaceWith(model) });
  const context = page.context();
  // The site's own page of the workspace asks before it is left with nothing saved; the default's does not.
  for (const [image, expected] of [["workspace", true], ["default", false]]) {
    const own = await context.newPage();
    await own.goto(`${server.origin}/${image}/`);
    await settled(own);
    assert.equal(await own.evaluate(() => !dispatchEvent(new Event("beforeunload", { cancelable: true }))), expected, image);
    await own.close();
  }
  await firstFrame(page);
  await agentReady(page);
  await ask(page, model, "What is the weather?");
  await until("the control's answer", async () => (await agentText(page)).includes("CONTROLANSWER"));
  await page.keyboard.type("/new\n", { delay: 20 });
  await until("a new conversation", async () => !(await agentText(page)).includes("CONTROLANSWER"));
  await ask(page, model, "Write the release plan");
  await until("the plan's answer", async () => (await agentText(page)).includes("PLANANSWER"));

  await page.keyboard.press("Control+Shift+S");
  await page.locator("#session-name").fill(name);
  await page.locator("#session-save").click();
  await until("the save", async () => await saveState(page) === "saved", 180_000);
  await page.close();
  model.close();
  // Every request the tabs try at the model from here on, the Workers' too: its server is shut and counts none.
  const attempts = [];
  context.on("request", request => { if (new URL(request.url()).origin === model.origin) attempts.push(request.method()); });

  const restore = async () => {
    const tab = await context.newPage();
    tab.setDefaultTimeout(30_000);
    await tab.goto(`${server.origin}/session/?name=${name}`);
    await settled(tab);
    assert.equal(await tab.evaluate(() => document.documentElement.dataset.dollyStatus), "ready", await tab.locator("#bootstrap-log").textContent());
    await firstFrame(tab);
    await windowNamed(tab, "Agent");
    return tab;
  };
  const first = await restore();
  let text = "";
  await until("the last answer on the restored screen", async () => (text = await agentText(first)).includes("PLANANSWER"))
    .catch(error => { throw new Error(`${error.message}; the agent's window says:\n${text}`); });
  assert.ok(!text.includes("CONTROLANSWER"), text);
  assert.match((await shell(first, "cat /workspace/plan.md")).output, /3\. Release/);
  assert.deepEqual(attempts, [], "the restored session asked the model");

  const second = await restore(), asked = [];
  assert.deepEqual(attempts, []);
  second.on("dialog", dialog => { asked.push(dialog.message()); void dialog.dismiss(); });
  await shell(first, "echo first > /workspace/tab");
  await shell(second, "echo second > /workspace/tab");
  await first.bringToFront();
  await first.keyboard.press("Control+Shift+S");
  await until("the first tab's save", async () => await saveState(first) === "saved", 180_000);
  await second.bringToFront();
  await second.keyboard.press("Control+Shift+S");
  await until("the second tab asked", () => asked.length > 0);
  assert.match(asked[0], /was saved from another tab/);
  await Promise.all([first.close(), second.close()]);
  const third = await restore();
  assert.equal((await shell(third, "cat /workspace/tab")).output, "first\n");
  await until("the third's agent", async () => (await agentText(third)).includes("PLANANSWER"));
  assert.deepEqual(attempts, []);
});
