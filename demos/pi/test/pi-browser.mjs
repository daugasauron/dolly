// Pi in the pi-agent image: package and model commands, rg and fd, its tools over
// Slop, the OpenRouter and Codex logins, session resume, the TUI against a
// scripted streaming provider, and each Claude model on OpenRouter through a
// stand-in that answers CORS as OpenRouter does. Usage: node demos/pi/test/pi-browser.mjs
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { createServer } from "node:http";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, recoveryPrompt, shellQuote } from "../../browser.mjs";
import { runFd, runRipgrep } from "../../rust/test/fixtures/rust-tools.mjs";
import { routeAttributes } from "../../../test/browser.mjs";

const credential = "Bearer sandbox-placeholder";
// The fixture model calls these tools, a response each, then answers. The last
// two responses act on a file twice at once, as models do: a command writes it
// and an edit changes it; a write and a download of it.
const tools = [
  [["write", { path: "/workspace/pi-http-test.txt", content: "pi crossed Dolly's HTTP broker\n日本語😀\n" }]],
  [["edit", { path: "/workspace/pi-http-test.txt", edits: [{ oldText: "HTTP broker", newText: "HTTP broker via edit" }] }]],
  [["bash", { command: "seq 1 3000 | tee /workspace/pi-lines.txt; printf 'old\\377\\n' > /workspace/pi-latin1.txt" }]],
  [["read", { path: "/workspace/pi-lines.txt" }]],
  [["edit", { path: "/workspace/pi-latin1.txt", edits: [{ oldText: "old", newText: "new" }] }]],
  [["bash", { command: "printf 'one\\n' > /workspace/pi-order.txt" }], ["edit", { path: "/workspace/pi-order.txt", edits: [{ oldText: "one", newText: "two" }] }]],
  [["write", { path: "/workspace/pi-download.txt", content: "DOLLY-PI-DOWNLOAD\n" }], ["download", { path: "pi-download.txt" }]],
];
const finalRequest = tools.length + 1;
const modelRequests = [];
const stream = { request: 0, phase: "idle" };

async function provider(request, response, path, headers) {
  if (path !== "/fixture/pi/v1/chat/completions" || request.method !== "POST") return false;
  const chunks = [];
  for await (const chunk of request) chunks.push(chunk);
  const payload = JSON.parse(Buffer.concat(chunks).toString());
  modelRequests.push({ authorization: request.headers.authorization, payload });
  const ordinal = payload.messages.filter(message => message.role === "assistant" && message.tool_calls).length + 1;
  const calls = tools[ordinal - 1];
  const chunk = (delta, finish_reason = null) =>
    ({ id: `chatcmpl-dolly-${ordinal}`, object: "chat.completion.chunk", created: 0, model: "dolly-test-model",
      choices: [{ index: 0, delta, finish_reason }] });
  const events = calls ? [
    chunk({ role: "assistant", tool_calls: calls.map(([name, input], index) => ({ index, id: `call_dolly_${ordinal}_${index}`,
      type: "function", function: { name, arguments: JSON.stringify(input) } })) }),
    chunk({}, "tool_calls"),
  ] : [chunk({ content: "日本語😀 DOLLY-PI-HTTP-" }), chunk({ content: "EDIT-OK" }), chunk({}, "stop")];
  response.writeHead(200, { ...headers, "content-type": "text/event-stream; charset=utf-8" });
  response.flushHeaders();
  Object.assign(stream, { request: ordinal, phase: "waiting" });
  // No bytes yet: the TUI's thinking indicator must animate on its own.
  await delay(750);
  for (const [index, event] of events.entries()) {
    const bytes = Buffer.from(`data: ${JSON.stringify(event)}\n\n`);
    // Split Unicode scalars on the wire, not just between SSE events.
    let start = 0;
    for (let offset = 0; offset < bytes.length; offset++) if (bytes[offset] >= 0x80) {
      response.write(bytes.subarray(start, offset + 1));
      start = offset + 1;
      await delay(25);
    }
    response.write(bytes.subarray(start));
    if (!calls && index === 0) {
      // The answer's first half must be visible before its second half is sent.
      stream.phase = "prefix";
      await delay(2000);
    } else await delay(100);
  }
  response.end("data: [DONE]\n\n");
  stream.phase = "done";
  return true;
}

// OpenRouter as a page meets it, on an origin of its own: preflights answered with the request
// headers openrouter.ai allowed on 13 December 2026, which leave out the Messages API's
// (anthropic-version, anthropic-dangerous-direct-browser-access), and chat completions answered.
const openRouterHeaders = "Authorization,User-Agent,X-Api-Key,X-CSRF-Token,X-Requested-With,Accept,Accept-Version," +
  "Content-Length,Content-Encoding,Content-MD5,Content-Type,Date,X-Api-Version,HTTP-Referer,X-Windowai-Title," +
  "X-Openrouter-Title,X-Title,X-Openrouter-Categories,X-Openrouter-App-Visibility,X-Session-Id,X-Openrouter-Trace," +
  "X-Stainless-Lang,X-Stainless-Package-Version,X-Stainless-OS,X-Stainless-Arch,X-Stainless-Runtime," +
  "X-Stainless-Runtime-Version,X-Stainless-Retry-Count,X-Stainless-Timeout,X-Stainless-Helper-Method,Protection-Key," +
  "Idempotency-Key,Payment-Authorization,PAYMENT-SIGNATURE,traceparent,tracestate,b3";
const claudeRequests = [];
const openRouter = createServer(async (request, response) => {
  const cors = { "access-control-allow-origin": "*" };
  if (request.method === "OPTIONS") {
    response.writeHead(204, { ...cors, "access-control-allow-methods": "GET,OPTIONS,PATCH,DELETE,POST,PUT",
      "access-control-allow-headers": openRouterHeaders, vary: "Access-Control-Request-Headers" }).end();
    return;
  }
  const chunks = [];
  for await (const chunk of request) chunks.push(chunk);
  if (request.method !== "POST" || request.url !== "/openrouter.ai/api/v1/chat/completions") {
    response.writeHead(404, cors).end();
    return;
  }
  const { model } = JSON.parse(Buffer.concat(chunks).toString());
  claudeRequests.push({ model, authorization: request.headers.authorization });
  const chunk = (delta, finish_reason = null) => `data: ${JSON.stringify({ id: "chatcmpl-claude", object: "chat.completion.chunk",
    created: 0, model, choices: [{ index: 0, delta, finish_reason }] })}\n\n`;
  response.writeHead(200, { ...cors, "content-type": "text/event-stream" });
  response.end(chunk({ role: "assistant", content: "DOLLY-CLAUDE-OK" }) + chunk({}, "stop") + "data: [DONE]\n\n");
});
await new Promise(listening => openRouter.listen(0, "127.0.0.1", listening));
const openRouterOrigin = `http://127.0.0.1:${openRouter.address().port}`;

for (const browser of browsers) await demoTest("pi", { image: "pi-agent", timeout: 900_000, browser, server: { handle: provider, fixtures: {
  "pi-tools.mjs": "demos/pi/test/fixtures/pi-tools.mjs",
  "pi-sessions.mjs": "demos/pi/test/fixtures/pi-sessions.mjs",
  "utf8-writer.c": "demos/javascript/test/fixtures/utf8-writer.c",
} } }, async ({ server, open }) => {
  const policy = { rules: [
    { origin: "https://auth.openai.com", path: "/oauth/token", methods: ["POST"] },
    { origin: server.origin, pathPrefix: "/fixture/pi/", methods: ["POST"], credentialHeaders: ["authorization"] },
    { origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] },
  ] };
  const piStarted = /Bash is not installed/;
  const terminal = await open({ policy, prompt: piStarted, viewport: { width: 1280, height: 1120 } });
  const { page, submit, run, start, prompt, waitText, text, input } = terminal;
  const http = () => page.evaluate(() => ({ active: __dolly.httpActive, requests: __dolly.httpRequestCount,
    completed: __dolly.httpCompletedRequestCount, frame: Number(document.documentElement.dataset.frameSequence ?? 0) }));
  // The image's entry starts Pi in /workspace, where its tools and ! commands run.
  await page.keyboard.type("! printf 'DOLLY-ENTRY-CWD=%s\\n' \"$(pwd)\"");
  await page.keyboard.press("Enter");
  await waitText(/DOLLY-ENTRY-CWD=\/workspace\s/);
  await page.keyboard.press("Control+d");
  await prompt(recoveryPrompt, terminal.pid);

  for (const command of [
    "janis --version && pi --version",
    "janis -m -e \"import { defineTelemetrySchema } from '@earendil-works/pi-telemetry'; if (defineTelemetrySchema('BROWSER') !== 'BROWSER') throw new Error('bad target workspace package')\"",
    "test -s /usr/lib/node_modules/@earendil-works/pi-coding-agent/dist/cli.js && test ! -e /usr/src/pi-source",
    `printf %s ${shellQuote(JSON.stringify({ openrouter: { type: "api_key", key: "sandbox-placeholder" },
      "openai-codex": { type: "oauth", access: "sandbox-placeholder", refresh: "sandbox-placeholder", expires: 4102444800000 } }))} > /home/dolly/.pi/agent/auth.json`,
    "pi --list-models openrouter | grep -q openrouter && pi --list-models openai-codex | grep -q openai-codex",
    "rm /home/dolly/.pi/agent/auth.json",
  ]) await run(command);
  await runRipgrep(submit);
  await runFd(submit);

  const before = (await http()).requests;
  assert.notEqual(await submit("pi install npm:@dolly-test/nonexistent-package@0.0.0"), 0, "Pi pretended npm installed a package");
  assert.equal((await http()).requests, before, "missing npm must fail before network access");

  // What the dolly skill teaches: amy installs, make -j fetches, Dolly's
  // headers link their clients, and an undeclared module's program exits 126.
  const skill = "/tmp/dolly-skill-test";
  await run("amy install zlib && amy installed | grep -q '^zlib '");
  await run(`mkdir ${skill} && cd ${skill} && printf '%s\\n' pi-tools.mjs utf8-writer.c > files.txt && ` +
    `printf '.RECIPEPREFIX = >\\nFILES := $(shell cat files.txt)\\nall: $(FILES)\\n$(FILES):\\n>@mkdir -p $(dir $@) && curl -fsS ${server.origin}/fixture/$@ -o $@\\n' > fetch.mk && ` +
    "make -j8 -f fetch.mk && test -s pi-tools.mjs && test -s utf8-writer.c");
  await run(`cd ${skill} && printf '#include <dolly/display.h>\\nint main(void) { dolly_display_surface s; return dolly_display_acquire(&s) || dolly_display_release(s.generation); }\\n' > display.c && ` +
    "cc display.c -o display && strings display | grep -q dolly.hostdisplay && ./display");
  await run(`cd ${skill} && cc display.c && ./a.out && file a.out /bin/cc | grep -c WebAssembly | grep -q '^2$'`);
  await run(`amy install libdolly-gpu > /dev/null && cd ${skill} && printf '#include <dolly/gpu.h>\\nint main(void) { dolly_gpu g; return dolly_gpu_open(&g, 64, 64); }\\n' > gpu.c && ` +
    "cc gpu.c -o gpu && strings gpu | grep -q dolly.hostgpu && ! grep -q 'REQUIRES HOST gpu@0' /etc/dolly/Dollyfile");
  assert.equal(await submit(`${skill}/gpu`), 126, "a program needing an undeclared module must exit 126");
  await run(`cd /workspace && rm -rf ${skill}`);

  const scratch = "/tmp/dolly-pi-test";
  await run(`mkdir ${scratch} && cd ${scratch} && for name in pi-tools.mjs pi-sessions.mjs utf8-writer.c; do curl -fsS ${server.origin}/fixture/$name -o $name || exit 1; done`);
  await run(`cc utf8-writer.c -o writer && janis -m pi-tools.mjs ${scratch}`);

  // An OpenRouter API key through pi-key, then Codex OAuth with a local token endpoint.
  const tokenRequests = [];
  const accountId = "acct_dolly_browser_fixture";
  const accessToken = [{ alg: "none", typ: "JWT" }, { "https://api.openai.com/auth": { chatgpt_account_id: accountId } }]
    .map(part => Buffer.from(JSON.stringify(part)).toString("base64url")).concat("dolly-browser-fixture").join(".");
  await page.route("https://auth.openai.com/oauth/token", route => {
    tokenRequests.push(route.request());
    return route.fulfill({ headers: { "access-control-allow-origin": "*" },
      json: { access_token: accessToken, refresh_token: "dolly-browser-refresh-token", expires_in: 3600 } });
  });
  await run("clear");
  // pi-key reads the key at a hidden prompt into the variable Pi reads for the provider; Pi's own /login would show it.
  const loginKey = "sk-or-v1-QZXJ7KWV2PLM9RTB4HNC";
  await run("! pi --offline --list-models openrouter | grep -q openrouter && clear");
  let pi = start("pi-key OPENROUTER_API_KEY --offline --list-models openrouter");
  await waitText(/OPENROUTER_API_KEY \(not shown\):/);
  // A typed and a pasted part of the key; no screen may show either.
  const screens = [];
  const watch = async pattern => {
    for (const deadline = Date.now() + 60_000; !pattern.test(screens.at(-1) ?? ""); screens.push(await text())) {
      assert.ok(Date.now() < deadline, `terminal never showed ${pattern}:\n${screens.at(-1)}`);
    }
  };
  await input(loginKey.slice(0, 13));
  assert.equal(await page.evaluate(key => __dolly.paste(key), loginKey.slice(13)), true);
  await input("\r");
  await watch(/openrouter\s/);
  assert.equal(await pi.done, 0);
  const secret = loginKey.slice(9), fragments = Array.from({ length: secret.length - 3 }, (_, index) => secret.slice(index, index + 4));
  const leaked = [...screens, await text()].find(screen => fragments.some(fragment => screen.includes(fragment)));
  assert.equal(leaked, undefined, `the key was shown:\n${leaked}`);
  await run(`! grep -rq ${secret} /home/dolly/.pi && clear`);
  pi = start("pi --offline --no-session");
  await waitText(piStarted);
  await input("/login openai-codex\r");
  await waitText(/Select OpenAI Codex login method/);
  await input("\r");
  assert.match(await waitText(/paste the authorization code/), /auth\.openai\.com\/oauth\/authorize/);
  assert.equal(await page.evaluate(() => __dolly.paste("dolly-browser-authorization-code")), true);
  await waitText(/> dolly-browser-authorization-code/); // Not a secret prompt: shown as typed.
  await input("\r");
  await waitText(/Logged in to OpenAI Codex/);
  await input("\x04");
  assert.equal(await pi.done, 0);
  await run(`grep -q ${accountId} /home/dolly/.pi/agent/auth.json && pi --list-models openai-codex | grep -q openai-codex`);
  assert.equal(tokenRequests.length, 1);
  assert.match(tokenRequests[0].headers()["content-type"], /^application\/x-www-form-urlencoded(?:;|$)/);
  const token = Object.fromEntries(new URLSearchParams(tokenRequests[0].postData()));
  assert.equal(token.grant_type, "authorization_code");
  assert.equal(token.code, "dolly-browser-authorization-code");
  assert.ok(token.code_verifier.length >= 43);
  assert.equal(token.redirect_uri, "http://localhost:1455/auth/callback");
  await run("rm /home/dolly/.pi/agent/auth.json");

  // Real Pi sessions are discovered, filtered and resumed in the TUI.
  await run(`janis -m pi-sessions.mjs ${scratch} && clear`);
  pi = start(`pi --session-dir ${scratch}/sessions`);
  await waitText(piStarted);
  await input("/resume\r");
  await waitText(/DOLLY-RESUME-PROOF-/);
  await page.keyboard.type('"DOLLY-RESUME-PROOF-11"');
  await waitText(/^(?![\s\S]*DOLLY-RESUME-PROOF-10)[\s\S]*DOLLY-RESUME-PROOF-11/);
  await page.keyboard.press("Enter");
  await waitText(/resume reply 11/);
  await page.keyboard.press("Control+d");
  assert.equal(await pi.done, 0);
  await run(`cd /workspace && rm -rf ${scratch}`);

  // The TUI against the scripted provider: ! commands, streamed child output,
  // copying, a live thinking indicator, incremental SSE and five upstream tools.
  const models = { providers: { "dolly-test": { baseUrl: `${server.origin}/fixture/pi/v1`, api: "openai-completions",
    apiKey: "sandbox-placeholder", models: [{ id: "dolly-test-model", name: "Dolly browser fixture", reasoning: false,
      input: ["text"], contextWindow: 32_000, maxTokens: 4_096, cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 } }] } } };
  await run(`printf %s ${shellQuote(JSON.stringify(models))} > /home/dolly/.pi/agent/models.json && touch /workspace/dolly-slop-bang-marker && clear`);
  pi = start("pi --provider dolly-test --model dolly-test-model --api-key sandbox-placeholder");
  await waitText(piStarted);
  await page.keyboard.type("! ls");
  await page.keyboard.press("Enter");
  await waitText(/(?:^|\n)[ \t]*dolly-slop-bang-marker[ \t]*(?:\r?\n|$)/);
  await page.keyboard.type("! slop -e -c 'x=$(exit 7); exit 19'; printf 'DOLLY-SLOP-STATUS=%s\\n' \"$?\"");
  await page.keyboard.press("Enter");
  await waitText(/DOLLY-SLOP-STATUS=7/);
  await page.keyboard.type("! printf 'DOLLY-CHILD-%s\\n' PREFIX; sleep 8; printf 'DOLLY-CHILD-%s\\n' SUFFIX");
  await page.keyboard.press("Enter");
  assert.doesNotMatch(await waitText(/DOLLY-CHILD-PREFIX/, 5000), /DOLLY-CHILD-SUFFIX/, "Pi buffered child output until exit");
  await text(); // selects the screen
  await page.keyboard.press("Control+Shift+C");
  await page.waitForFunction(() => navigator.clipboard.readText().then(text =>
    text.includes("DOLLY-CHILD-PREFIX") && !text.includes("DOLLY-CHILD-SUFFIX")), null, { timeout: 5000 });
  await waitText(/DOLLY-CHILD-SUFFIX/);

  const request = "Use the write tool to create the requested file.";
  const requestsBefore = (await http()).requests;
  await input(request);
  await page.keyboard.press("Enter");
  let thinking;
  while (!(thinking = await http()).active || thinking.requests === requestsBefore) await delay(20);
  await delay(350);
  const thinkingAfter = await http();
  assert.equal(thinkingAfter.active, true, "the fixture response ended before the thinking-animation check");
  assert.ok(thinkingAfter.frame > thinking.frame, "Pi's thinking indicator did not animate while HTTP was active");
  let baseline = null;
  for (let deadline = Date.now() + 60_000; ; await delay(20)) {
    assert.ok(Date.now() < deadline, `Pi never rendered the final response prefix: ${JSON.stringify(stream)}`);
    if (stream.request !== finalRequest) continue;
    if (stream.phase === "waiting" && baseline === null) baseline = (await http()).frame;
    if (stream.phase === "done") assert.fail("Pi buffered the final response until after its suffix");
    if (stream.phase === "prefix" && baseline !== null && (await http()).frame !== baseline) break;
  }
  // Pi's raw mode clears ISIG: Ctrl+C while the response streams is its input
  // (clear the editor), not SIGINT.
  await page.keyboard.type("DOLLY-CTRL-C-DRAFT");
  await waitText(/DOLLY-CTRL-C-DRAFT/);
  assert.equal(stream.phase, "prefix", "the response finished before Ctrl+C");
  await page.keyboard.press("Control+c");
  await waitText(/^(?![\s\S]*DOLLY-CTRL-C-DRAFT)/);
  await waitText(/日本語😀 DOLLY-PI-HTTP-EDIT-OK/);
  for (let deadline = Date.now() + 30_000; (await http()).completed !== requestsBefore + finalRequest; await delay(100)) {
    assert.ok(Date.now() < deadline, "Pi's fixture requests did not complete");
  }
  assert.equal(modelRequests.length, finalRequest);
  assert.ok(modelRequests.every(request => request.authorization === credential));
  assert.ok(modelRequests.every(request => !JSON.stringify(request.payload).includes(credential)),
    "the credential crossed into Pi's JSON payload");
  assert.ok(modelRequests[0].payload.messages.some(message => message.role === "user" &&
    JSON.stringify(message.content).includes(request)));
  // Each request carries one more tool result in upstream Pi's own wording.
  const results = modelRequests.slice(1).map(({ payload }) =>
    JSON.stringify(payload.messages.filter(message => message.role === "tool").at(-1)?.content));
  for (const [index, expected] of [
    /Successfully wrote to \/workspace\/pi-http-test\.txt/,
    /Successfully replaced 1 block\(s\) in \/workspace\/pi-http-test\.txt/,
    /Showing lines 1001-3000 of 3000\. Full output: \/tmp\/pi-bash-[0-9a-f]+\.log/,
    /Showing lines 1-2000 of 3001\. Use offset=2001 to continue/,
    /Successfully replaced 1 block\(s\) in \/workspace\/pi-latin1\.txt/,
    /Successfully replaced 1 block\(s\) in \/workspace\/pi-order\.txt/,
  ].entries()) assert.match(results[index], expected, `Pi ${tools[index][0][0]} tool result`);
  const fullOutput = results[2].match(/\/tmp\/pi-bash-[0-9a-f]+\.log/)[0];
  const saved = page.waitForEvent("download");
  await page.locator("#downloads button").first().click();
  assert.equal(await readFile(await (await saved).path(), "utf8"), "DOLLY-PI-DOWNLOAD\n");
  await input("/quit");
  await page.keyboard.press("Enter");
  assert.equal(await pi.done, 0);
  for (const command of [
    "grep -q \"pi crossed Dolly's HTTP broker via edit\" /workspace/pi-http-test.txt",
    "grep -q '日本語😀' /workspace/pi-http-test.txt",
    `cmp ${fullOutput} /workspace/pi-lines.txt`,
    "printf 'new\\377\\n' | cmp - /workspace/pi-latin1.txt",
    "test \"$(cat /workspace/pi-order.txt)\" = two",
  ]) await run(command);

  // Each Claude model Pi lists for OpenRouter answers in a page in development mode, which keeps
  // every request header Pi sends: the relay takes OpenRouter's requests to the stand-in above.
  claudeRequests.length = 0;
  const claude = await open({ prompt: piStarted, setup: page => routeAttributes(page,
    { relays: [{ origin: "https://openrouter.ai", through: `${openRouterOrigin}/`, credentialHeaders: ["authorization"] }] }) });
  await claude.page.keyboard.press("Control+d");
  await claude.prompt(recoveryPrompt, claude.pid);
  const key = "sk-or-v1-dolly-claude-test";
  await claude.run(`OPENROUTER_API_KEY=${key} pi --offline --list-models openrouter | ` +
    "awk '$2 ~ /anthropic\\/claude/ && $2 !~ /:batch$/ { print $2 }' > /tmp/claude.txt");
  await claude.run(`for model in $(cat /tmp/claude.txt); do OPENROUTER_API_KEY=${key} pi --no-session --provider openrouter ` +
    "--model $model -p 'Say ok.' | grep -q DOLLY-CLAUDE-OK || echo $model >> /tmp/claude-failed.txt; done");
  if (await claude.submit("test -e /tmp/claude-failed.txt") === 0) {
    await claude.run("clear; cat /tmp/claude-failed.txt");
    assert.fail(`Claude models that did not answer:\n${await claude.text()}`);
  }
  const answered = new Set(claudeRequests.map(({ model }) => model));
  assert.ok(answered.size > 0 && claudeRequests.every(({ authorization }) => authorization === `Bearer ${key}`), "no Claude model answered");
  await claude.run(`test "$(wc -l < /tmp/claude.txt)" -eq ${answered.size}`);
});
openRouter.close();
