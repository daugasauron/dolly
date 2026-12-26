// Models in this tab: nothing is fetched before a button is pressed, a question asked too early waits, a model whose download breaks off comes
// all the same, another model answers the same question under it, and the first one comes back without being fetched again.
// Usage: [DOLLY_BROWSER=firefox] node demos/chat/test/chat-browser.mjs; pictures go to build/chat-*.png
import assert from "node:assert/strict";
import { demoTest } from "../../browser.mjs";
import { browsers } from "../../browsers.mjs";
import { publisher } from "../../draw-me/test/publisher.mjs";
import { handle as serve } from "../play.mjs";

// The small model's file must be on this machine: MODEL names it, else .cache has it. A server here stands in for Hugging Face.
const stand = await publisher(process.env.MODEL ?? ".cache/Qwen3.5-0.8B-fb044e93939a70469c905781334f5de1e6c8b608ced6cbc8c9249bd4127d9526.gguf", 200e6);
const handle = (request, response, path, headers) => serve(request, response, path, headers, text => text.replace("model.source.url,", `"${stand.origin}/model",`));

const [browser] = browsers;
await demoTest("chat", { image: "chat", webgpu: "window", browser, timeout: 285_000, server: { handle } }, async ({ open }) => {
  const { page } = await open({ prompt: null, path: "/chat/", viewport: { width: 1280, height: 800 } });
  const shot = name => page.screenshot({ path: `build/chat-${browser}-${name}.png` });
  const model = name => page.locator(".model", { has: page.getByText(name, { exact: true }) }), last = page.locator("article").last();
  // The last question's answers, once there are so many.
  const answers = async many => {
    await page.waitForFunction(many => document.querySelector("#says.wrong") || document.querySelectorAll("article:last-of-type .answer").length === many && document.querySelector("article:last-of-type .others"), many, { timeout: 150_000 });
    assert.equal(await page.locator("#says.wrong").count(), 0, await page.locator("#says").textContent());
    return { by: await last.locator(".measured").allTextContents(), said: await last.locator(".answer").allTextContents() };
  };
  const ask = async words => { await page.locator("#words").fill(words); await page.locator("#words").press("Enter"); };

  await model("Qwen3.5-0.8B").waitFor({ timeout: 60_000 });
  await ask("What is the capital of France? Answer with its name.");
  assert.match(await page.locator("#says").textContent(), /waits/);
  await shot("start");
  assert.equal(stand.starts.length, 0, "nothing is fetched before the button");
  await model("Qwen3.5-0.8B").getByRole("button").click();
  let { by, said } = await answers(1);
  assert.match(said[0], /Paris/);
  assert.match(by[0], /^Qwen3\.5-0\.8B \d+ tokens a second$/);
  assert.equal(stand.starts.length, 2, `the break is continued: ${stand.starts}`);
  assert.ok(stand.starts[1] > 0 && stand.starts[1] <= 200e6, `from where it stopped: ${stand.starts}`);

  await last.getByRole("button", { name: "Ask another model" }).click();
  await last.getByRole("button", { name: /^LFM3-1.7B/ }).click();
  ({ by, said } = await answers(2));
  assert.match(by[1], /^LFM3-1\.7B/);
  assert.match(said[1], /Paris/);
  await shot("two");

  // Back to the first, which is still here and knows what was said before it came.
  await model("Qwen3.5-0.8B").getByRole("button", { name: "Use", exact: true }).click();
  await page.waitForFunction(() => /0\.8B is ready/.test(document.querySelector("#says").textContent), undefined, { timeout: 60_000 });
  assert.equal(stand.starts.length, 2, "it is not fetched again");
  await ask("Which city did you just name? One word.");
  ({ said } = await answers(1));
  assert.match(said[0], /Paris/);
  await model("LFM3-1.7B").getByRole("button", { name: "Remove" }).click();
  await model("LFM3-1.7B").getByRole("button", { name: "Get 1.1 GB" }).waitFor();
});
stand.server.close();
stand.server.closeAllConnections();
