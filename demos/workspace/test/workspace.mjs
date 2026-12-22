// What the workspace's tests share: a scripted model on an origin of its own, the workspace opened
// against it as a company's recipe would have it (its model, its HTTP rows), and what cher shows.
import { createServer } from "node:http";
import { composed } from "../../../test/browser.mjs";
import { delay } from "../../browser.mjs";
import { frameBox, share, shell, until } from "../../landing/test/landing.mjs";

const textOf = ({ content }) => typeof content === "string" ? content : (content ?? []).map(part => part.text ?? "").join("");
export const cors = (request, origin) => ({ "access-control-allow-origin": origin, vary: "origin", "access-control-allow-methods": "GET, POST",
  "access-control-allow-headers": request.headers["access-control-request-headers"] ?? "" });

// An OpenAI-compatible endpoint. SCRIPTS: { says, calls, answer }: for the user's message that holds
// `says`, its calls one a turn ([tool, input], or a function of the results so far giving one), then
// the answer. turns holds each request: the system prompt, the tools' names and the results' texts
// and count of pictures.
export async function scriptedModel(scripts) {
  const model = { origin: "", pageOrigin: "*", turns: [], scripts };
  const server = createServer(async (request, response) => {
    if (request.method === "OPTIONS") return response.writeHead(204, cors(request, model.pageOrigin)).end();
    const chunks = [];
    for await (const chunk of request) chunks.push(chunk);
    const { messages, tools = [] } = JSON.parse(Buffer.concat(chunks).toString());
    const said = script => messages.findLastIndex(message => message.role === "user" && textOf(message).includes(script.says));
    const script = model.scripts.filter(script => said(script) >= 0).sort((left, right) => said(right) - said(left))[0];
    const since = script ? messages.slice(said(script)) : [];
    const results = since.filter(({ role }) => role === "tool").map(textOf);
    model.turns.push({ system: textOf(messages[0]), tools: tools.map(tool => tool.function.name), results, authorization: request.headers.authorization,
      images: messages.flatMap(({ content }) => Array.isArray(content) ? content : []).filter(part => part.type === "image_url").map(part => part.image_url.url) });
    const step = script?.calls?.[since.filter(({ role, tool_calls }) => role === "assistant" && tool_calls).length];
    const call = typeof step === "function" ? step(results) : step;
    const chunk = (delta, finish_reason = null) => `data: ${JSON.stringify({ id: `chatcmpl-${model.turns.length}`, object: "chat.completion.chunk",
      created: 0, model: "scripted", choices: [{ index: 0, delta, finish_reason }] })}\n\n`;
    response.writeHead(200, { ...cors(request, model.pageOrigin), "content-type": "text/event-stream; charset=utf-8" }).end((call
      ? chunk({ role: "assistant", tool_calls: [{ index: 0, id: `call_${model.turns.length}`, type: "function",
        function: { name: call[0], arguments: JSON.stringify(call[1]) } }] }) + chunk({}, "tool_calls")
      : chunk({ role: "assistant", content: script?.answer ?? "No script for that." }) + chunk({}, "stop")) + "data: [DONE]\n\n");
  });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  model.origin = `http://127.0.0.1:${server.address().port}`;
  model.close = () => server.close();
  return model;
}

// open() options for the workspace with MODEL, more HTTP rows and files; console@0 gives the test a
// shell of its own (landing.mjs's shell).
export const workspaceWith = (model, { http = [], files = {}, setup } = {}) => composed(["console"], [], { base: "workspace",
  http: [`HTTP POST ${model.origin}/v1/chat/completions authorization`, ...http], setup, entry: "/bin/foreground /usr/bin/cher workspace",
  files: {
    "/home/dolly/.pi/agent/models.json": JSON.stringify({ providers: { company: { baseUrl: `${model.origin}/v1`, api: "openai-completions",
      apiKey: "scripted", models: [{ id: "scripted", name: "Scripted", reasoning: false, input: ["text", "image"], contextWindow: 200_000,
        maxTokens: 4_096, cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 } }] } } }),
    "/home/dolly/.pi/agent/settings.json": JSON.stringify({ enableInstallTelemetry: false, images: { autoResize: false }, shellPath: "/bin/slop",
      theme: "dolly", tuiMode: "regular", defaultProvider: "company", defaultModel: "scripted" }),
    ...files,
  } });

// cher's windows as `cherctl list` prints them, by name.
export async function windows(page) {
  const { output } = await shell(page, "cherctl list");
  return output.trim().split("\n").filter(Boolean).map(line => {
    const [id, workspace, flags, x, y, width, height, ...name] = line.split(" ");
    return { id, workspace: Number(workspace), flags: flags.split(","), x: Number(x), y: Number(y), width: Number(width), height: Number(height), name: name.join(" ") };
  });
}
export const windowNamed = (page, name, timeout = 120_000) =>
  until(`${name}'s window`, async () => (await windows(page)).find(window => window.name === name), timeout);
// cher's windows once HOLDS is true of them: a window's size is its program's answer to cher's, which
// comes some time after the window. Where that never is, the error has every window's place and size.
export async function windowsWhen(page, what, holds, timeout = 10_000) {
  let open = [];
  await until(what, async () => holds(open = await windows(page)), timeout)
    .catch(error => { throw new Error(`${error.message}; the windows: ${JSON.stringify(open)}`); });
  return open;
}

// The person's message typed and sent, and the model's last answer waited for: the results it got.
export async function ask(page, model, message, timeout = 300_000) {
  const script = model.scripts.find(({ says }) => message.includes(says)), turns = model.turns.length;
  await page.keyboard.type(message, { delay: 5 });
  await page.keyboard.press("Enter");
  await until(`the answer to "${message}"`, () => model.turns.length >= turns + (script.calls?.length ?? 0) + 1, timeout)
    .catch(error => { throw new Error(`${error.message}: ${model.turns.length - turns} requests, the results ` +
      `${JSON.stringify(model.turns.at(-1)?.results)}`); });
  return model.turns.at(-1).results;
}

// The agent's message field clicked, as a person does who comes back to it from another window.
export async function clickField(page) {
  const { x, y, width, height } = await windowNamed(page, "Agent"), box = await frameBox(page);
  await page.mouse.click(box.x + (x + width / 2) * box.scale, box.y + (y + height - 80) * box.scale);
}

// The text at the end of the agent's conversation, as a person copies it: each line above the message
// field dragged over, from the lowest up, Ctrl+C, and Dolly's clipboard read; the lines from top to
// bottom, without what of a line's first letter the drag leaves out.
export async function agentText(page, lines = 10) {
  const { x, y, width, height } = await windowNamed(page, "Agent"), box = await frameBox(page);
  const point = (left, top) => [box.x + (x + left) * box.scale, box.y + (y + top) * box.scale];
  // The conversation is a column of 820 pixels at most in the middle of what the list of projects, 272
  // on a wide window, leaves; the field below it takes 130.
  const list = width > 900 ? 272 : 0, left = list + Math.max(28, (width - list - 820) / 2) + 4, right = width - 40, said = [];
  for (let line = 0; line < lines; line++) {
    const top = height - 140 - line * 20;
    if (top < 80) break;
    await shell(page, "printf '' > /dev/clip");
    await page.mouse.move(...point(left, top));
    await page.mouse.down();
    await page.mouse.move(...point(left + 60, top), { steps: 2 });
    await page.mouse.move(...point(right, top), { steps: 3 });
    await page.mouse.up();
    await page.keyboard.press("Control+c");
    await delay(150);
    const { output } = await shell(page, "cat /dev/clip");
    if (output && output !== said[0]) said.unshift(output);
  }
  await clickField(page);
  return said.join("\n");
}

// The agent's window with its message field ready: its border is the accent's while it has the keys.
export async function agentReady(page) {
  await windowNamed(page, "Agent");
  const { frame } = await frameBox(page);
  const low = { x: 0, y: Math.round(frame.height * 0.7), width: frame.width, height: Math.round(frame.height * 0.28) };
  await until("the agent's message field ready", async () => await share(page, low, [0x7e, 0x71, 0x3b]) * low.width * low.height > 300, 120_000);
}

// The page's note on the GPU, which lies over Send for some seconds after the window comes, seen and gone.
export async function noteGone(page) {
  const shown = () => page.locator("#gpu-status").evaluateAll(notes =>
    notes.some(note => note.checkVisibility({ visibilityProperty: true, opacityProperty: true })));
  await until("the note on the GPU", async () => await page.locator("#gpu-status").count() > 0);
  await until("that note gone", async () => !await shown());
}
