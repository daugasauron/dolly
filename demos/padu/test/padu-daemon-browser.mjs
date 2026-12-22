// Padu's provider side without its window: `padu-provider-test`, which drives the same driver the
// daemon does, finds Pi, starts `pi --mode rpc`, and runs a turn against a scripted model that
// calls a tool and then answers. Usage: node demos/padu/test/padu-daemon-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest, installProbe, shellQuote } from "../../browser.mjs";

const answer = "PADU-ANSWER 日本語", made = "/tmp/padu-tool.txt";
const requests = [];
async function model(request, response, path, headers) {
  if (path !== "/fixture/padu/v1/chat/completions" || request.method !== "POST") return false;
  const chunks = [];
  for await (const chunk of request) chunks.push(chunk);
  const { messages } = JSON.parse(Buffer.concat(chunks).toString());
  requests.push(messages);
  const send = (delta, finish_reason = null) => response.write(`data: ${JSON.stringify({ id: "chatcmpl-padu", created: 0,
    object: "chat.completion.chunk", model: "scripted", choices: [{ index: 0, delta, finish_reason }] })}\n\n`);
  response.writeHead(200, { ...headers, "content-type": "text/event-stream; charset=utf-8" });
  if (messages.at(-1).role === "tool") {
    for (const part of answer.split(" ")) send({ content: `${part} ` });
    send({}, "stop");
  } else {
    send({ role: "assistant", tool_calls: [{ index: 0, id: "call_padu", type: "function",
      function: { name: "bash", arguments: JSON.stringify({ command: `echo made-by-the-tool | tee ${made}` }) } }] });
    send({}, "tool_calls");
  }
  response.end("data: [DONE]\n\n");
  return true;
}

const probe = await installProbe("padu");
for (const browser of browsers) await demoTest("padu daemon", { image: "padu", timeout: 600_000, browser,
  server: { handle: model } }, async ({ server, open }) => {
  requests.length = 0;
  const { run } = await open({ ...probe, policy: { rules: [
    { origin: server.origin, pathPrefix: "/fixture/padu/", methods: ["POST"], credentialHeaders: ["authorization"] }] } });
  const models = { providers: { scripted: { baseUrl: `${server.origin}/fixture/padu/v1`, api: "openai-completions", apiKey: "placeholder",
    models: [{ id: "scripted", name: "Scripted", reasoning: false, input: ["text"], contextWindow: 32_000, maxTokens: 4_096,
      cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 } }] } } };
  await run(`printf %s ${shellQuote(JSON.stringify(models))} > /home/dolly/.pi/agent/models.json`);
  await run("padu-provider-test probe pi --json > /tmp/probe.json && grep -q '\"installed\": true' /tmp/probe.json");
  // "[m]ode": the search is a process too, and would find its own words.
  const running = "grep -q '[m]ode rpc' /proc/processes";
  await run("cd /tmp && (padu-provider-test turn pi 'Make the file.' --model scripted/scripted --timeout 120 --json > /tmp/turn.json & " +
    `for t in $(seq 1 100); do ${running} && touch /tmp/pi-ran; sleep 0.1; test -s /tmp/turn.json && break; done; wait) && test -f /tmp/pi-ran`);
  await run(`grep -q '"success": true' /tmp/turn.json && grep -q '${answer}' /tmp/turn.json`);
  await run(`grep -q made-by-the-tool ${made}`);
  assert.equal(requests.length, 2, "one request for the tool call, one for the answer");
  assert.match(JSON.stringify(requests[1].at(-1)), /made-by-the-tool/);
  // The driver ends Pi with itself.
  await run(`! ${running}`);
});
