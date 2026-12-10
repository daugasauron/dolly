// Pi on the desktop (pi-desktop): in Ghostty on the desktop, Pi with a scripted model on an origin of
// its own is asked to open the System Monitor; the model has the desktop tool press Ctrl+Alt+S
// through xdotool, and the monitor's window comes up. The tool's result returns the screen to the
// model as a PNG (x11-shot), and desktop_screenshot does so again when asked.
// Usage: [DOLLY_BROWSER=firefox] node demos/pi/test/pi-desktop-browser.mjs
import assert from "node:assert/strict";
import { createServer } from "node:http";
import { mkdir } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { composed } from "../../../test/browser.mjs";
import { accent, click, closeStartBrowser, evidence, focusedFrame, ghostty, near, sleep, taskbar, type, until } from "../../desktop/test/gpu-desktop.mjs";

let pageOrigin;
const cors = request => ({ "access-control-allow-origin": pageOrigin, vary: "origin", "access-control-allow-methods": "POST",
  "access-control-allow-headers": request.headers["access-control-request-headers"] ?? "" });
// The model: per request of the user, its next tool call from the results so far, or its answer.
const scripts = [
  { says: "Open the System Monitor.", next: results => !results.length
    ? { call: ["desktop", { actions: [{ type: "key", keys: "ctrl+alt+s" }, { type: "wait", ms: 4000 }] }] }
    : { answer: "MONITOR-OPEN" } },
  { says: "Look at the screen.", next: results => !results.length ? { call: ["desktop_screenshot", {}] } : { answer: "LOOKED" } },
];
// Each tool result the model was given, and whether a PNG came with it.
const seen = [];
const provider = createServer(async (request, response) => {
  if (request.method === "OPTIONS") return response.writeHead(204, cors(request)).end();
  const chunks = [];
  for await (const chunk of request) chunks.push(chunk);
  const { messages } = JSON.parse(Buffer.concat(chunks).toString());
  const parts = ({ content }) => typeof content === "string" ? [{ type: "text", text: content }] : content ?? [];
  const text = message => parts(message).map(part => part.text ?? "").join("");
  // The request: the last user message that says one of the scripts' words (a tool's image may follow it as another).
  const asked = messages.findLastIndex(message => message.role === "user" && scripts.some(({ says }) => text(message).includes(says)));
  const script = scripts.find(({ says }) => text(messages[asked]).includes(says));
  const after = messages.slice(asked + 1);
  const results = after.filter(({ role }) => role === "tool").map(text);
  if (results.length) seen.push({ says: script.says, result: results.at(-1),
    png: after.some(message => parts(message).some(part => part.type === "image_url" && /^data:image\/png;base64,iVBOR/.test(part.image_url?.url ?? ""))) });
  const { call, answer } = script.next(results);
  const chunk = (delta, finish_reason = null) =>
    `data: ${JSON.stringify({ id: "chatcmpl-scripted", object: "chat.completion.chunk", created: 0, model: "scripted",
      choices: [{ index: 0, delta, finish_reason }] })}\n\n`;
  response.writeHead(200, { ...cors(request), "content-type": "text/event-stream; charset=utf-8" }).end((call
    ? chunk({ role: "assistant", tool_calls: [{ index: 0, id: `call_${results.length}`, type: "function",
      function: { name: call[0], arguments: JSON.stringify(call[1]) } }] }) + chunk({}, "tool_calls")
    : chunk({ role: "assistant", content: answer }) + chunk({}, "stop")) + "data: [DONE]\n\n");
});
await new Promise(resolve => provider.listen(0, "127.0.0.1", resolve));
const llm = `http://127.0.0.1:${provider.address().port}`;
const models = JSON.stringify({ providers: { scripted: { baseUrl: `${llm}/v1`, api: "openai-completions", apiKey: "scripted",
  models: [{ id: "scripted", name: "Scripted", reasoning: false, input: ["text", "image"], contextWindow: 32_000, maxTokens: 4_096,
    cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 } }] } } }, null, 2);
const image = await composed(["download", "html", "http", "threads", "upload"], ["pi-desktop"], { base: "desktop",
  files: { "/home/dolly/.pi/agent/models.json": models }, entry: "/bin/foreground -i /bin/slop /etc/dolly/init.slop" });

for (const browser of browsers) await demoTest("pi desktop", { image: "desktop", timeout: 900_000, browser }, async ({ server, open }) => {
  await mkdir(evidence, { recursive: true });
  pageOrigin = server.origin;
  seen.length = 0;
  const name = `${browser}-pi-desktop`;
  const policy = { rules: [{ origin: llm, path: "/v1/chat/completions", methods: ["POST"] }] };
  const { page } = await open({ ...image, policy, prompt: null, viewport: { width: 1600, height: 900 } });
  await page.waitForFunction(() => __dolly.transport.graphicsActive() && document.querySelector("#display").width === 1600,
    null, { timeout: 300_000, polling: 100 });
  await until(page, name, () => taskbar(page), 240, "the desktop's taskbar");
  await closeStartBrowser(page, name);
  await click(page, [1000, 450]);
  // Ghostty, focused at the screen's top left under the taskbar (IceWM's placement): what is typed goes to Pi.
  await ghostty(page, name);
  await type(page, "pi --offline --no-session --provider scripted --model scripted\n");
  await sleep(15_000);
  await type(page, "Open the System Monitor.\n");
  await until(page, name, async () => {
    const frame = await focusedFrame(page);
    return frame && await near(page, [frame[0] + 4, frame[1] + 24, Math.floor((frame[2] - frame[0]) / 2), 60], accent) > 500;
  }, 120, "the System Monitor opened by Pi's desktop tool");
  await page.screenshot({ path: `${evidence}${name}.png` });
  await until(page, name, async () => seen.length >= 1, 60, "the tool's result reached the model");
  assert.match(seen[0].result, /Did 2 action/);
  assert.ok(seen[0].png, "the desktop tool returns the screen as a PNG");
  // Back to Pi's window by its title bar, left of the monitor's, then a look.
  await click(page, [100, 37]);
  await sleep(1500);
  await type(page, "Look at the screen.\n");
  await until(page, name, async () => seen.length >= 2, 60, "desktop_screenshot's result reached the model");
  assert.match(seen[1].result, /The screen now/);
  assert.ok(seen[1].png, "desktop_screenshot returns the screen as a PNG");
  console.log(`pi desktop ${browser}: Pi opened the System Monitor and saw the screen twice`);
});
provider.close();
