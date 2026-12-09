// cyndi's console in cyndi-sales, as a user has it, in Chrome and Firefox: the cursor where the
// next character goes; Pi installed in it with `amy install pi-dolly`, whose shell tool, asked by
// a scripted model, adds a cell that draws a square and runs it with the cyndi command; Pi's
// /login keeping the API key pasted, byte for byte; a drag and a double click copying the
// console's text; a paste larger than the terminal's input (4 KiB) arriving whole.
// Usage: [DOLLY_BROWSER=firefox] node demos/cyndi/test/cyndi-console-browser.mjs
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { createServer } from "node:http";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, framePoint, shellQuote, waitForDisplay } from "../../browser.mjs";
import { chord, click, clickAndType, consoleButton, firstLine, green, inConsole, shows, square, toolbar, type, until } from "./window.mjs";

// The console in the window's pixels: its first cell's top left, its extent, and a cell's size.
const screen = { left: 653, top: 451, right: 1262, bottom: 750, cell: 6.78, row: 16 };

// A model for Pi that asks for one command, then answers: Pi's shell tool adds a cell that draws
// a square and runs it with the cyndi command. What each request held is kept.
const piCommand = `n=$(printf '%s\\n' '# %% From Pi' 'import matplotlib.pyplot as plt' ` +
  `'plt.figure(figsize=(1, 1)).add_axes((0, 0, 1, 1), facecolor="#00ff00")' | cyndi add) && cyndi run "$n"`;
const requests = [];
const provider = createServer(async (request, response) => {
  const cors = { "access-control-allow-origin": request.headers.origin ?? "*", "access-control-allow-headers": "*",
    "access-control-allow-methods": "POST, OPTIONS" };
  if (request.method === "OPTIONS") return response.writeHead(204, cors).end();
  const chunks = [];
  for await (const chunk of request) chunks.push(chunk);
  const { messages } = JSON.parse(Buffer.concat(chunks).toString());
  const text = ({ content }) => typeof content === "string" ? content : (content ?? []).map(part => part.text ?? "").join("");
  const results = messages.filter(({ role }) => role === "tool").map(text);
  requests.push({ system: text(messages[0]), results });
  const chunk = (delta, finish_reason = null) => `data: ${JSON.stringify({ id: "chatcmpl-scripted", object: "chat.completion.chunk",
    created: 0, model: "scripted", choices: [{ index: 0, delta, finish_reason }] })}\n\n`;
  response.writeHead(200, { ...cors, "content-type": "text/event-stream; charset=utf-8" }).end((results.length
    ? chunk({ role: "assistant", content: "The cell drew its square." }) + chunk({}, "stop")
    : chunk({ role: "assistant", tool_calls: [{ index: 0, id: "call_0", type: "function",
        function: { name: "bash", arguments: JSON.stringify({ command: piCommand }) } }] }) + chunk({}, "tool_calls")) + "data: [DONE]\n\n");
});
await new Promise(resolve => provider.listen(0, "127.0.0.1", resolve));
const llm = `http://127.0.0.1:${provider.address().port}`;
const models = JSON.stringify({ providers: { scripted: { baseUrl: `${llm}/v1`, api: "openai-completions", apiKey: "scripted",
  models: [{ id: "scripted", name: "Scripted", reasoning: false, input: ["text"], contextWindow: 32_000, maxTokens: 4_096,
    cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 } }] } } });

// A key of OpenRouter's shape, and a text larger than the terminal's input.
const key = `sk-or-v1-${"0123456789abcdef".repeat(4)}`;
const large = Array.from({ length: 400 }, (_, line) => `line ${line}: ${"abcdefghij".repeat(3)}\n`).join("");

// What the console shows, as awaited: the terminal's cursor, as { cursor, text }, the left edge of
// its block (cyndi's yellow at 0x90 over the background, the console having the keys) and the
// right edge of the text before it across the middle of its row; or Pi, once it has the keys: no
// cursor block (Pi hides it, drawing its own) and its editor's rule, a row lit across more of the
// console than a line of text lights (88% against 74%).
function consoleShows({ left, top, right, bottom, row, pi = false }) {
  const { width } = displaySnapshot, data = displaySnapshot.getContext("2d").getImageData(0, 0, width, bottom).data;
  const near = (x, y, rgb) => [0, 1, 2].reduce((sum, at) => sum + Math.abs(data[(y * width + x) * 4 + at] - rgb[at]), 0) < 30;
  const block = (x, y) => [0, 1, 2, 3].every(step => near(x + step, y, [0x98, 0x87, 0x43]));
  let ruled = false;
  for (let y = top; y < bottom; y++) {
    let lit = 0;
    for (let x = left; x < right; x++) {
      lit += data[(y * width + x) * 4] > 0x50 ? 1 : 0;
      if (!block(x, y)) continue;
      if (pi) return null;
      let text = x - 1;
      while (text > left && near(text, y + row / 2, [0x26, 0x26, 0x26])) text--;
      return { cursor: x, text };
    }
    ruled ||= lit > (right - left) * 0.8;
  }
  return pi && ruled;
}

for (const browser of browsers) {
  await demoTest("cyndi's console and pi", { image: "cyndi-sales", browser, timeout: 1_500_000 }, async ({ open }) => {
    const { page } = await open({ prompt: null, policy: { rules: [{ origin: llm, path: "/v1/chat/completions", methods: ["POST"] }] } });
    requests.length = 0;
    await page.waitForFunction(() => __dolly.transport.graphicsActive(), null, { timeout: 120_000 });
    await delay(3000);
    await click(page, consoleButton, toolbar);
    await clickAndType(page, ...inConsole, "clear\n");
    await delay(2000);

    // The cursor after sixty keys typed at the prompt, in its eightieth cell: where the next key
    // goes, the letters' own spacing (a pixel) after the last. Cells a whole pixel wide drifted
    // from the letters, seventeen pixels by then.
    await type(page, "M".repeat(60));
    await delay(1000);
    const { cursor, text } = await waitForDisplay(page, consoleShows, screen);
    assert.ok(cursor - text >= 1 && cursor - text <= 3, `the cursor is ${cursor - text - 1} pixels after the text`);
    await page.keyboard.press("Enter");

    // Pi, installed from the console, then started against the scripted model once installed.
    await type(page, `amy install pi-dolly && mkdir -p ~/.pi/agent && printf %s ${shellQuote(models)} > ~/.pi/agent/models.json && ` +
      "pi --offline --no-session --provider scripted --model scripted\n");
    // Keys typed before Pi has the terminal reach it as a line, the terminal's (cooked: its Enter
    // a line feed, which Pi takes for Shift+Enter, a new line): the prompt waits for Pi's screen.
    await waitForDisplay(page, consoleShows, { ...screen, pi: true }, { timeout: 600_000 });
    await delay(3000);
    await type(page, "Add a cell that draws a green square and run it.\n");
    await shows(page, green, "the cell Pi added and ran", { timeout: 300_000 });
    for (let tries = 0; requests.length < 2 && tries < 60; tries++) await delay(1000);
    assert.equal(requests.length, 2, "Pi asked its model twice");
    assert.match(requests[0].system, /cyndi/, "Pi's prompt has the cyndi skill");
    assert.match(requests[1].results.join("\n"), /\[\d+\] From Pi: done\na figure, 100 by 100/);
    await delay(3000);

    // /login with an API key, pasted with Ctrl+Shift+V; then out of Pi.
    await type(page, "/login");
    await delay(2000);
    await page.keyboard.press("Enter");
    await delay(2000);
    await page.keyboard.press("ArrowDown");
    await delay(1000);
    await page.keyboard.press("Enter");
    await delay(2000);
    await type(page, "openrouter");
    await delay(2000);
    await page.keyboard.press("Enter");
    await delay(2000);
    await page.evaluate(text => navigator.clipboard.writeText(text), key);
    await page.keyboard.press("Control+Shift+V");
    await delay(1000);
    await page.keyboard.press("Enter");
    await delay(3000);
    await chord(page, "d");
    await waitForDisplay(page, consoleShows, screen, { timeout: 60_000 });

    // A drag across a line of output copies it, a double click a word of it.
    await type(page, "clear; printf 'copy-%s word\\n' 0123456789\n");
    await delay(2000);
    const middle = screen.top + screen.row / 2;
    const copied = async copy => {
      await page.evaluate(() => { delete document.documentElement.dataset.clipboardCopy; });
      await copy();
      await page.waitForFunction(() => document.documentElement.dataset.clipboardCopy === "copied");
      return page.evaluate(() => navigator.clipboard.readText());
    };
    assert.equal(await copied(async () => {
      await page.mouse.move(...await framePoint(page, screen.left + 1, middle));
      await page.mouse.down();
      await page.mouse.move(...await framePoint(page, screen.left + 40 * screen.cell, middle), { steps: 8 });
      await page.mouse.up();
    }), "copy-0123456789 word");
    assert.equal(await copied(async () => page.mouse.dblclick(...await framePoint(page, screen.left + 17.5 * screen.cell, middle))), "word");

    // A paste of 16 KB, read whole: the terminal took 4 KiB of it, and the rest was dropped.
    await click(page, ...inConsole);
    await type(page, "cat > /tmp/pasted\n");
    await delay(1000);
    await page.evaluate(text => navigator.clipboard.writeText(text), large);
    await page.keyboard.press("Control+Shift+V");
    await chord(page, "d");

    // The key Pi keeps and the file the paste wrote, as a cell reads them.
    await chord(page, "l");
    await click(page, 40, firstLine);
    await chord(page, "End");
    await type(page, `\n# %%\nimport hashlib, json\n${square(`json.load(open("/home/dolly/.pi/agent/auth.json"))["openrouter"]["key"] == "${key}" and \
hashlib.sha256(open("/tmp/pasted", "rb").read()).hexdigest() == "${createHash("sha256").update(large).digest("hex")}"`)}\n`);
    await until(page, "the key as pasted and the whole paste");
  });
}
provider.close();
