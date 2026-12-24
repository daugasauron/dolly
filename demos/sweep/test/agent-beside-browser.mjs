// Pi at work in a terminal and the city of its files beside it, under cher on gpu@0 with a real adapter. The model is a script: it asks for
// the tool calls below, one after another; Pi runs them on the real files, and what lights up is what Pi's extension tells.
// Usage: [DOLLY_BROWSER=firefox] [SHOTS=DIRECTORY] node demos/sweep/test/agent-beside-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest } from "../../browser.mjs";

const shots = process.env.SHOTS;
// The task: seconds in the bar's clock.
const calls = [
  ["bash", { command: "grep -ln clock demos/cher/*.c demos/cher/*.mojo demos/cher/README.md demos/cher/keys" }],
  ["read", { path: "demos/cher/README.md" }],
  ["read", { path: "demos/cher/bar.c" }],
  ["read", { path: "demos/cher/text.h" }],
  ["read", { path: "demos/cher/keys" }],
  ["edit", { path: "demos/cher/bar.c", edits: [{ oldText: "static char clock_format[128] = \"%a %d %b %H:%M\"", newText: "static char clock_format[128] = \"%a %d %b %H:%M:%S\"" }] }],
  ["bash", { command: "grep -n 'clock_format' demos/cher/bar.c && grep -n 'bar-clock' demos/cher/keys docs/display.md" }],
  ["write", { path: "demos/cher/test/bar-clock.txt", content: "%a %d %b %H:%M:%S\n" }],
];
const done = { count: 0 };
async function handle(request, response, path, headers) {
  if (path !== "/fixture/model/chat/completions" || request.method !== "POST") return false;
  const chunks = [];
  for await (const chunk of request) chunks.push(chunk);
  const { messages } = JSON.parse(Buffer.concat(chunks).toString()), last = messages.findLastIndex(message => message.role === "user");
  const turn = messages.slice(last).filter(message => message.role === "assistant" && message.tool_calls).length;
  const about = JSON.stringify(messages[last].content).match(/Explain the file (\S+):/)?.[1];
  const steps = about ? [about, "README.md", "docs/display.md"].map(path => ["read", { path }]) : calls;
  if (about) done.about = about, done.reads = turn;
  else done.count = turn;
  await delay(1500);
  const event = (delta, finish_reason = null) => `data: ${JSON.stringify({ id: `turn-${turn}`, object: "chat.completion.chunk", created: 0, model: "script", choices: [{ index: 0, delta, finish_reason }] })}\n\n`;
  response.writeHead(200, { ...headers, "content-type": "text/event-stream; charset=utf-8" });
  const call = steps[turn];
  response.end((call
    ? event({ role: "assistant", tool_calls: [{ index: 0, id: `call-${turn}`, type: "function", function: { name: call[0], arguments: JSON.stringify(call[1]) } }] }) + event({}, "tool_calls")
    : event({ role: "assistant", content: about ? `A script answers here, not a model: it read ${about} and two more.` : "The bar's clock shows seconds now." }) + event({}, "stop")) + "data: [DONE]\n\n");
  return true;
}

for (const browser of browsers) await demoTest("an agent and its files", { image: "agent-beside", webgpu: "window", browser, server: { handle },
  launch: { chromium: [], firefox: { "dom.webgpu.allow-present-without-readback": false } }[browser], timeout: 400_000 }, async ({ server, open }) => {
  const began = Date.now();
  const { page } = await open({ prompt: null, viewport: { width: 2200, height: 1240 },
    policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/model/", methods: ["POST"], credentialHeaders: ["authorization"] }] } });
  page.on("console", message => console.log(`page: ${message.text()}`));
  const shot = async what => { if (shots) await page.screenshot({ path: `${shots}/beside-${browser}-${what}.png` }); };
  try {
    await page.waitForFunction(() => globalThis.__dolly?.gpu?.stats?.presents > 60, null, { timeout: 180_000, polling: 100 });
    await delay(6000);
    console.log(`from the link to both windows: ${Date.now() - began} ms`);
    await shot("1-open");
    const models = { providers: { script: { baseUrl: `${server.origin}/fixture/model`, api: "openai-completions", apiKey: "none",
      models: [{ id: "script", name: "a script", reasoning: false, input: ["text"], contextWindow: 64_000, maxTokens: 4_096, cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 } }] } } };
    // Pasted whole, as a person would: text put in at once as a phone's keyboard does is cut after some 130 characters.
    const paste = text => page.evaluate(text => {
      const clipboardData = new DataTransfer();
      clipboardData.setData("text/plain", text);
      document.activeElement.dispatchEvent(new ClipboardEvent("paste", { clipboardData, bubbles: true, cancelable: true }));
    }, text);
    await paste(`printf %s '${"0123456789".repeat(500)}' | wc -c`);
    await delay(1500);
    await page.keyboard.press("Enter");
    await delay(1500);
    await shot("1-pasted");
    await paste(`printf %s '${JSON.stringify(models)}' > ~/.pi/agent/models.json; clear; pi --provider script --model script`);
    await delay(1000);
    await page.keyboard.press("Enter");
    await delay(9000);
    await shot("2-pi");
    await page.keyboard.insertText("Show seconds in the bar's clock.");
    await page.keyboard.press("Enter");
    for (let turn = 1; turn <= calls.length; turn++) {
      const until = Date.now() + 60_000;
      while (done.count < turn && Date.now() < until) await delay(100);
      assert.ok(done.count >= turn, `Pi made call ${turn}`);
      await delay(700);
      await shot(`3-call-${turn}`);
    }
    await delay(3000);
    await shot("4-done");
    // A house is touched and asked about: the city writes the question, Pi's extension puts it to Pi.
    await page.mouse.click(1650, 640);
    await delay(2500);
    await shot("5-touched");
    await page.keyboard.press("1");
    const until = Date.now() + 60_000;
    while (!(done.reads >= 3) && Date.now() < until) await delay(100);
    assert.ok(done.reads >= 3, `Pi read for the question about ${done.about}`);
    console.log(`asked about ${done.about}`);
    await delay(2500);
    await shot("6-answered");
    // The same files watched without a record: what a round of asking them all takes is in the third window's title.
    await page.mouse.click(300, 900);
    await page.keyboard.press("Control+C");
    await page.keyboard.press("Control+C");
    await delay(1500);
    await page.keyboard.insertText("sweep -l /usr/src/dolly & sleep 12; for i in 1 2 3; do echo $i > demos/watched-$i.txt; done");
    await page.keyboard.press("Enter");
    await delay(18_000);
    await shot("7-watched");
    // Then a small build and a checkout's like: many files written by programs that tell nobody.
    await page.keyboard.insertText("for i in 1 2 3 4 5; do cp -R demos/cher demos/copy-$i; done");
    await page.keyboard.press("Enter");
    await delay(6000);
    await shot("8-copied");
  } catch (error) { await shot("failed"); throw error; }
});
