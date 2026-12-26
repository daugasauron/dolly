// The packages pi-durable and pi-roam, with a scripted model on an origin of its own. A durable agent
// whose process is killed while its command runs goes on when it is started again: the model hears that
// the command was interrupted, and it runs once; a second agent in the folder is refused meanwhile.
// A Pi session handed to tmux by /roam goes on there, left and attached again.
// Usage: node demos/pi/test/packages-browser.mjs
import assert from "node:assert/strict";
import { createServer } from "node:http";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { workbench } from "../../../test/browser.mjs";

let pageOrigin, asked = [];
const textOf = ({ content }) => typeof content === "string" ? content : (content ?? []).map(part => part.text ?? "").join("");
const provider = createServer(async (request, response) => {
  const cors = { "access-control-allow-origin": pageOrigin, vary: "origin", "access-control-allow-methods": "POST",
    "access-control-allow-headers": request.headers["access-control-request-headers"] ?? "" };
  if (request.method === "OPTIONS") return response.writeHead(204, cors).end();
  const chunks = [];
  for await (const chunk of request) chunks.push(chunk);
  const { messages } = JSON.parse(Buffer.concat(chunks).toString()), last = messages.at(-1);
  asked.push({ role: last.role, text: textOf(last) });
  const delta = textOf(last) === "Count the notes" ? { tool_calls: [{ index: 0, id: "call_1", type: "function",
    function: { name: "bash", arguments: JSON.stringify({ command: "echo begun >> log; sleep 600; echo done >> log" }) } }] }
    : { content: last.role === "tool" ? "The count was cut short." : `Answer ${messages.filter(({ role }) => role === "user").length}.` };
  const chunk = (delta, finish_reason = null) => `data: ${JSON.stringify({ id: "scripted", object: "chat.completion.chunk", created: 0,
    model: "scripted", choices: [{ index: 0, delta, finish_reason }] })}\n\n`;
  response.writeHead(200, { ...cors, "content-type": "text/event-stream; charset=utf-8" })
    .end(chunk({ role: "assistant", ...delta }) + chunk({}, delta.tool_calls ? "tool_calls" : "stop") + "data: [DONE]\n\n");
});
await new Promise(resolve => provider.listen(0, "127.0.0.1", resolve));
const llm = `http://127.0.0.1:${provider.address().port}`;
const files = {
  "/etc/pi-test/models.json": JSON.stringify({ providers: { scripted: { baseUrl: `${llm}/v1`, api: "openai-completions", apiKey: "scripted", models: [{ id: "scripted" }] } } }),
  "/etc/pi-test/settings.json": JSON.stringify({ defaultProvider: "scripted", defaultModel: "scripted" }),
};
const start = "mkdir -p ~/.pi/agent /tmp/notes; cp /etc/pi-test/* ~/.pi/agent; cd /tmp/notes; clear";

// Enter comes when the words stand in Pi's field with the folder's line under it: earlier, Pi's list of commands, which
// is drawn between the two, takes it.
for (const browser of browsers) {
  const session = (name, work) => demoTest(name, { image: "system", browser, timeout: 300_000 }, async ({ server, open }) => {
    pageOrigin = server.origin;
    asked = [];
    const dolly = await open({ ...await workbench(["threads"], [name], { files }),
      policy: { rules: [{ origin: llm, path: "/v1/chat/completions", methods: ["POST"] }] } });
    await dolly.run(start);
    await work({ ...dolly, say: async words => {
      await dolly.page.keyboard.type(words, { delay: 40 });
      await dolly.waitText(new RegExp(`^${words}\\s*\\n─+\\s*\\n/tmp/notes`, "m"));
      await dolly.page.keyboard.press("Enter");
    } });
  });
  await session("pi-durable", async ({ run, text }) => {
    // A second one in the folder is refused while the first runs; after the kill its number is another living program's.
    await run("pi-durable Count the notes & while ! test -e log; do sleep 1; done; pi-durable 2> /tmp/second; test $? = 1 && " +
      "grep \"runs this folder's agent\" /tmp/second && kill -9 $(cat /run/pi-durable-*); refused=$?; wait; " +
      "sleep 600 & printf %s $! > $(echo /run/pi-durable-*); test $refused = 0");
    assert.equal(asked.length, 1);
    await run("pi-durable");
    assert.match(await text(), /The count was cut short\./);
    assert.deepEqual(asked.map(({ role }) => role), ["user", "tool"]);
    assert.match(asked[1].text, /interrupted/i);
    await run("test \"$(cat log)\" = begun");
    await run("pi-durable", 1);
    assert.match(await text(), /nothing was left undone/);
  });
  await session("pi-roam", async ({ start, run, text, waitText, prompt, page, say }) => {
    start("pi");
    await waitText(/\[Extensions\]\s+roam/, 120_000);
    await say("first question");
    await waitText(/Answer 1\./);
    await say("/roam notes");
    await waitText(/scripted\s*\n\[pi\] 1:notes/);
    await say("second question");
    await waitText(/Answer 2\./);
    await page.keyboard.press("Control+b");
    await page.keyboard.press("d");
    // Pi puts the cursor back as it exits, so the prompt stands on tmux's "[detached ...]" line.
    await prompt(/^dolly:[^\n]*\$/m);
    await run("clear; tmux -L pi ls && ls ~/.local/share/Trash/files");
    assert.match(await text(), /^pi: 1 windows[^]*\.jsonl/m);
    start("clear; tmux -L pi attach");
    await waitText(/Answer 2\./);
    await say("third question");
    await waitText(/Answer 3\./);
  });
}
provider.close();
