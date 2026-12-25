// docs/company.md's files, taken out of it by its own command as a customer's agent does: the recipe
// is one the parser takes, and the gateway passes on what its configuration lists, with the
// service's key, for the page of a signed-in person alone.
import { stream } from "@earendil-works/pi-ai/api/anthropic-messages";
import assert from "node:assert/strict";
import { execFile, execFileSync, spawn } from "node:child_process";
import { Agent, createServer, request } from "node:http";
import { mkdtemp, mkdir, readFile, rm, symlink, utimes, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { Readable } from "node:stream";
import test from "node:test";
import { promisify } from "node:util";
import { inspectDollyfile } from "../site/dollyfile-view.mjs";

const guide = new URL("../docs/company.md", import.meta.url).pathname;
const project = await mkdtemp(join(tmpdir(), "dolly-company-"));
test.after(() => rm(project, { recursive: true }));
const [, extract] = /^node -e '\n([^]*?)' GUIDE NAME 'COMPANY'$/m.exec(await readFile(guide, "utf8"));
const written = execFileSync("node", ["-e", extract, guide, "bolt-desk", "Bolt & Co"], { cwd: project, encoding: "utf8" }).trim().split("\n");
const read = file => readFile(join(project, file), "utf8");

// The service: what it was asked, and with which key.
const asked = [];
let signed; // the last request's headers
let refusal; // the status and text of its answer, when it refuses
let secondHalf; // of a streamed answer, when the second half may be sent
const service = createServer((incoming, response) => {
  const chunks = [];
  incoming.on("data", chunk => chunks.push(chunk)).on("end", () => {
    const { authorization, cookie } = signed = incoming.headers;
    asked.push({ method: incoming.method, url: incoming.url, authorization, key: incoming.headers["api-key"], cookie, body: Buffer.concat(chunks).toString() });
    if (incoming.url === "/wiki/away") return response.writeHead(302, { location: `http://127.0.0.1:${service.address().port}/taken` }).end();
    if (incoming.url === "/wiki/broken") return response.writeHead(200, { "content-length": "100" }).write("half", () => response.destroy());
    if (incoming.url === "/wiki/cut") return response.writeHead(200).write("half", () => response.destroy());
    if (incoming.url === "/wiki/list") return response.writeHead(200, { link: `<http://127.0.0.1:${service.address().port}/wiki/list?page=2>; rel="next", <https://elsewhere.example/>; rel="help"` }).end();
    if (incoming.url === "/wiki/none") return response.writeHead(204).end();
    if (refusal) return response.writeHead(refusal[0]).end(refusal[1]);
    if (secondHalf) return claude(response);
    response.writeHead(200, { "content-type": "text/plain", "set-cookie": "secret=1" }).end("data: answered");
  });
});
await new Promise(done => service.listen(0, "127.0.0.1", done));
test.after(() => service.close());

// Claude's streamed answer: its first half, and the second once secondHalf is done.
async function claude(response) {
  const send = part => response.write(`event: ${part.type}\ndata: ${JSON.stringify(part)}\n\n`);
  response.writeHead(200, { "content-type": "text/event-stream" });
  send({ type: "message_start", message: { id: "msg_1", type: "message", role: "assistant", model: "m", content: [], stop_reason: null, usage: { input_tokens: 1, output_tokens: 1 } } });
  send({ type: "content_block_start", index: 0, content_block: { type: "text", text: "" } });
  for (const text of ["First half, ", "second half."]) {
    send({ type: "content_block_delta", index: 0, delta: { type: "text_delta", text } });
    await secondHalf;
  }
  send({ type: "content_block_stop", index: 0 });
  send({ type: "message_delta", delta: { stop_reason: "end_turn" }, usage: { output_tokens: 6 } });
  send({ type: "message_stop" });
  response.end();
}

// The AWS CLI, which prints the role's credentials.
const role = { AccessKeyId: "AKIDEXAMPLE", SecretAccessKey: "wJalrXUtnFEMI/K7MDENG+bPxRfiCYEXAMPLEKEY", SessionToken: "session/token==" };
await mkdir(join(project, "bin"));
await writeFile(join(project, "bin/aws"), `#!/bin/sh\n[ "$*" = "configure export-credentials" ] && cat role.json\n`, { mode: 0o755 });
await writeFile(join(project, "role.json"), JSON.stringify(role));
const env = { ...process.env, PATH: `${join(project, "bin")}:${process.env.PATH}` };

async function gateway(changes = {}) {
  const free = createServer();
  await new Promise(done => free.listen(0, "127.0.0.1", done));
  const { port } = free.address(), address = `http://localhost:${port}`, to = `http://127.0.0.1:${service.address().port}`;
  await new Promise(done => free.close(done));
  const configuration = JSON.parse(await read("gateway.json"));
  for (const entry of configuration.services) entry.to = `${to}${entry.at}`;
  configuration.services.push({ at: "/azure/", to: `${to}/azure/`, header: ["api-key", "$LLM_KEY"], allow: ["POST x"] },
    { at: "/token/", to: `${to}/token/`, bearer_command: ["echo", "printed"], allow: ["GET x"] },
    { at: "/aws/", to: `${to}/aws/`, aws: ["bedrock", "eu-west-1"], allow: ["POST v1/messages"] },
    { at: "/vertex/", to: `${to}/v1/projects/p/locations/eu/publishers/anthropic/models/`, bearer_command: ["echo", "printed"], allow: ["POST v1/messages"] },
    { at: "/teams/", to: "$HOOK", allow: ["POST "] });
  await writeFile(join(project, "test.json"), JSON.stringify({ ...configuration, address, port, ...changes }));
  await writeFile(join(project, "keys.env"), `# keys\nLLM_KEY=llm=key\nWIKI_TOKEN=wiki-key\nGITHUB_TOKEN= "git-key" \nHOOK=${to}/secret-hook\n`);
  await mkdir(join(project, "bolt-desk"), { recursive: true });
  await writeFile(join(project, "bolt-desk/index.html"), "the page");
  await writeFile(join(project, "bolt-desk/models.json"), await read("public/models.json"));
  const child = spawn("python3", ["gateway.py", "test.json"], { cwd: project, env, stdio: ["ignore", "pipe", "ignore"] });
  test.after(() => child.kill());
  await new Promise((done, failed) => { child.stdout.once("data", done); child.once("exit", failed); });
  // One connection for all, as a browser keeps it. fetch() sets Host and Sec-Fetch-* itself; a browser's are given here.
  const agent = new Agent({ keepAlive: true, maxSockets: 1 });
  test.after(() => agent.destroy());
  const send = (method, path, headers, body) => new Promise((done, failed) => request({ host: "127.0.0.1", port, method, path,
    agent, headers: { host: `localhost:${port}`, "sec-fetch-site": "same-origin", "sec-fetch-mode": "cors", ...headers } }, done).on("error", failed).end(body));
  return Object.assign(async (method, path, headers = {}, body) => {
    const response = await send(method, path, headers, body);
    let text = "";
    for await (const part of response.setEncoding("utf8")) text += part;
    return { status: response.statusCode, headers: response.headers, text };
  }, { async fetch(url, { method, headers, body }) {
    const { pathname, search } = new URL(url), response = await send(method, pathname + search, { ...Object.fromEntries(new Headers(headers)), "content-length": String(Buffer.byteLength(body)) }, body);
    return new Response(Readable.toWeb(response), { status: response.statusCode, headers: response.headers });
  } });
}
test("the recipe declares what the guide says", async () => {
  assert.equal(written.length, 11);
  const { image, httpPolicy, entry } = inspectDollyfile(await read("Dollyfile-bolt-desk"), "Dollyfile-bolt-desk");
  assert.equal(image, "bolt-desk");
  assert.match(await read("public/index.html"), /<title>Bolt & Co workspace/);
  assert.deepEqual(entry, ["/bin/foreground", "/usr/bin/cher", "workspace"]);
  const { address, site, services } = JSON.parse(await read("gateway.json"));
  assert.equal(site, "bolt-desk");
  for (const { origin, path, pathPrefix, credentialHeaders } of httpPolicy.rules) {
    assert.equal(origin, address);
    assert.ok(services.some(({ at }) => (path ?? pathPrefix).startsWith(at)), "a row for a path the gateway does not serve");
    assert.ok(!credentialHeaders.includes("authorization"), "the sandbox has no key to send");
  }
  execFileSync("node", ["--check", join(project, "public/main.mjs")]);
});

test("an upgrade takes the page's own files alone", async () => {
  const [, names] = /^ +\}' guide\.md NAME 'COMPANY' (.+)$/m.exec(await readFile(guide, "utf8")), files = names.split(" ");
  const taken = execFileSync("node", ["-e", extract, guide, "bolt-desk", "Bolt & Co", ...files], { cwd: project, encoding: "utf8" });
  assert.deepEqual(taken.trim().split("\n").sort(), files.sort());
  assert.ok(files.includes("public/main.mjs") && files.includes("gateway.py"));
});

test("check.mjs refuses a recipe with a row past the gateway", async () => {
  const other = join(project, "Dollyfile-other"), row = "HTTP POST https://api.openai.com/v1/responses authorization";
  await symlink(new URL("../node_modules", import.meta.url).pathname, join(project, "node_modules"));
  await writeFile(other, `${row}\n`);
  await assert.rejects(promisify(execFile)("node", ["check.mjs"], { cwd: project }), ({ code, stdout }) => code === 1 && stdout.includes(row) && !stdout.includes("localhost"));
  await rm(other);
});

const forModel = '{"model":"company-model","messages":[]}';
test("the gateway passes on what is listed, with the service's key", async () => {
  const ask = await gateway();
  const model = await ask("POST", "/llm/v1/chat/completions", { cookie: "sign-on=1", authorization: "Bearer another's" }, forModel);
  assert.deepEqual([model.status, model.text, model.headers["set-cookie"]], [200, "data: answered", undefined]);
  assert.match(model.headers["content-security-policy"], /^sandbox;/);
  assert.deepEqual(asked.at(-1), { method: "POST", url: "/llm/v1/chat/completions", authorization: "Bearer llm=key", key: undefined, cookie: undefined, body: forModel });
  const page = await ask("GET", "/");
  assert.deepEqual([page.text, page.headers["cross-origin-opener-policy"], page.headers["cross-origin-embedder-policy"]], ["the page", "same-origin", "require-corp"]);
  assert.match(page.headers["content-security-policy"], /^default-src 'self'; script-src /);
  await ask("GET", "/git/acme/shop.git/info/refs?service=git-upload-pack");
  assert.deepEqual([asked.at(-1).url, asked.at(-1).authorization], ["/git/acme/shop.git/info/refs?service=git-upload-pack", `Basic ${btoa("x-access-token:git-key")}`]);
  await ask("POST", "/azure/x", {}, "{}");
  assert.deepEqual([asked.at(-1).key, asked.at(-1).authorization], ["llm=key", undefined]);
  await ask("GET", "/token/x");
  assert.equal(asked.at(-1).authorization, "Bearer printed");
  const claude = body => ask("POST", "/vertex/v1/messages?beta=true", { "anthropic-version": "2023-06-01" }, JSON.stringify(body));
  await claude({ model: "claude-opus-5-5", stream: true, messages: [] });
  assert.deepEqual([asked.at(-1).url, JSON.parse(asked.at(-1).body), signed["anthropic-version"]], ["/v1/projects/p/locations/eu/publishers/anthropic/models/claude-opus-5-5:streamRawPredict",
    { stream: true, messages: [], anthropic_version: "vertex-2023-10-16" }, undefined]);
  await claude({ model: "claude-haiku-4-5@20251001" });
  assert.match(asked.at(-1).url, /claude-haiku-4-5@20251001:rawPredict$/);
  assert.equal((await claude({ model: "../../google/models/x" })).status, 403);
  await ask("POST", "/teams/", {}, "{}");
  assert.equal(asked.at(-1).url, "/secret-hook");
  for (const path of ["/wiki/folder/", "/wiki/Q3%20reports/f%C3%BCr%20B%26B.txt"]) {
    assert.equal((await ask("GET", path)).status, 200, path);
    assert.equal(asked.at(-1).url, path);
  }
  const { link } = (await ask("GET", "/wiki/list")).headers;
  assert.match(link, /^<http:\/\/localhost:\d+\/wiki\/list\?page=2>; rel="next", <https:\/\/elsewhere\.example\/>; rel="help"$/, "the next page is asked through the gateway");
  assert.equal((await ask("GET", "/wiki/away")).status, 302);
  assert.equal(asked.at(-1).url, "/wiki/away", "the redirect was not followed");
});

test("a browser asks for the page's files each time, and keeps those named by their digest", async () => {
  const ask = await gateway(), site = join(project, "bolt-desk"), folder = "0a".repeat(8);
  const pack = `image/dist/packs/${"0a".repeat(32)}.snapshot.gz`, named = [pack, `${folder}/main.mjs`], others = ["main.mjs", `workspace/${folder}/x`];
  for (const file of [...named, ...others]) {
    await mkdir(dirname(join(site, file)), { recursive: true });
    await writeFile(join(site, file), "a file");
  }
  const page = await ask("GET", "/"), dated = { "if-modified-since": page.headers["last-modified"] };
  assert.equal(page.headers["cache-control"], "no-cache");
  for (const file of named) assert.match((await ask("GET", `/${file}`)).headers["cache-control"], /^max-age=\d{8}, immutable$/, file);
  for (const file of others) assert.equal((await ask("GET", `/${file}`)).headers["cache-control"], "no-cache", file);
  assert.equal((await ask("GET", `/${"0b".repeat(8)}/main.mjs`)).headers["cache-control"], "no-store");
  // 0.1.11's page empties the browser's cache; this one never does, whatever a sign-on in front lets through.
  const me = await ask("GET", "/me"), asks = [...(await read("public/main.mjs")).matchAll(/"\.(\/me\b[^"]*)"/g)].map(([, path]) => path);
  assert.deepEqual([me.headers["cache-control"], me.headers["clear-site-data"], me.headers["set-cookie"]], ["no-store", '"cache"', undefined]);
  assert.ok(asks.length);
  for (const path of asks) assert.deepEqual(await ask("GET", path).then(({ status, text, headers }) => [status, text, headers["clear-site-data"]]), [200, me.text, undefined], path);
  assert.equal((await ask("GET", "/", dated)).status, 304);
  // The site of last month put back in its place.
  await utimes(join(site, "index.html"), new Date("2026-01-02"), new Date("2026-01-02"));
  assert.deepEqual(await ask("GET", "/", dated).then(({ status, text }) => [status, text]), [200, "the page"]);
});

test("the gateway refuses the rest and asks no service", async () => {
  const ask = await gateway(), before = asked.length;
  for (const [method, path, headers] of [
    ["GET", "/llm/v1/models"], ["POST", "/wiki/index.md"], ["DELETE", "/wiki/index.md"], ["GET", "/git/other/shop.git/info/refs"], ["POST", "/git/acme/shop.git/git-receive-pack"],
    ["GET", "/wiki/../llm/x"], ["GET", "/wiki/%2e%2e/x"], ["GET", "/wiki/..;/x"], ["GET", "/wiki//x"], ["GET", "/wiki/x//y"], ["GET", "/wiki/x//"], ["GET", "/wiki/x%2fy"], ["GET", "/wiki/x%c0%afy"], ["GET", "/wiki/x%2541"], ["GET", "/wiki/%61"], ["GET", "/wiki/x/./y"], ["GET", "/wiki/x\\y"], ["POST", "/elsewhere"],
    ["GET", "/wiki/a", { "sec-fetch-site": "cross-site" }], ["GET", "/wiki/a", { "sec-fetch-mode": "navigate" }], ["GET", "/wiki/a", { host: "evil.example" }],
  ]) {
    const answer = await ask(method, path, headers, method === "POST" ? "x".repeat(1 << 20) : undefined);
    assert.equal(answer.status, 403, `${method} ${path} ${JSON.stringify(headers)}: ${answer.text}`);
    assert.equal(JSON.parse(answer.text).refused_by, "gateway");
  }
  assert.equal(asked.length, before);
});

test("the company's key answers for the models of models.json alone", async () => {
  const ask = await gateway(), before = asked.length;
  for (const body of ['{"model":"dearest-model"}', '{"model":"dearest-model","model":"company-model"}', '{"model":"company-model","Model":"dearest-model"}',
    '{"messages":[{"model":"company-model"}]}', '[["model","company-model"]]', '{"model":["company-model"]}',
    Buffer.from(forModel, "utf16le"), `\ufeff${forModel}`, "[".repeat(1e5), "{}", ""]) {
    const answer = await ask("POST", "/llm/v1/chat/completions", {}, body);
    assert.deepEqual([answer.status, JSON.parse(answer.text).error.message], [403, "this workspace may ask company-model and no other model"], body.slice(0, 80));
  }
  assert.equal(asked.length, before);
  // A service may honour a charset the gateway did not read the body in: "+AG0-odel" is "model" in UTF-7. Nor is it packed.
  assert.equal((await ask("POST", "/llm/v1/chat/completions", { "content-type": "application/json; charset=utf-7", "content-encoding": "br" }, '{"model":"company-model","+AG0-odel":"dearest-model"}')).status, 200);
  assert.deepEqual([signed["content-type"], signed["content-encoding"]], ["application/json", undefined]);
  assert.equal((await ask("POST", "/llm/v1/chat/completions", {}, forModel)).status, 200);
});

test("a body whose length is not said is refused, and none is taken for the next request", async () => {
  const ask = await gateway();
  assert.equal((await ask("POST", "/llm/v1/chat/completions", { "transfer-encoding": "chunked" }, "{}")).status, 400);
  assert.equal((await ask("POST", "/llm/v1/chat/completions", { "content-length": String(65 * 2 ** 20) }, Buffer.alloc(65 * 2 ** 20))).status, 400);
  // A page's file asked with a body that is itself a request: the next answer is the next request's.
  const inner = "GET /wiki/smuggled HTTP/1.1\r\nHost: x\r\n\r\n", before = asked.length;
  assert.equal((await ask("GET", "/", { "content-length": String(inner.length) }, inner)).text, "the page");
  assert.equal(JSON.parse((await ask("GET", "/me")).text).person, "Your Name");
  assert.equal(asked.length, before);
});

test("an answer that breaks off does not look whole", async () => {
  const ask = await gateway();
  for (const path of ["/wiki/broken", "/wiki/cut"]) await assert.rejects(ask("GET", path), /aborted|ECONNRESET|socket hang up/, path);
  assert.equal((await ask("GET", "/wiki/none")).status, 204);
});

test("a request to Bedrock is signed with the machine's role, as AWS signs it", async () => {
  const body = '{"model":"global.anthropic.claude-haiku-4-5-20251001-v1:0"}', message = ask => ask("POST", "/aws/v1/messages?beta=true", { "content-type": "application/json" }, body);
  assert.equal((await message(await gateway())).status, 200);
  assert.equal(signed["x-amz-security-token"], role.SessionToken);
  assert.match(signed.authorization, /SignedHeaders=content-type;host;x-amz-date;x-amz-security-token,/);
  // For one moment and these credentials, what AWS's own library gives (botocore 1.45.6, SigV4Auth).
  // The second path is one with a model's id in it, whose colon AWS wants escaped in what is signed.
  const { stdout } = await promisify(execFile)("python3", ["-c", `import gateway, time
now = time.gmtime(1798000000)
gateway.time.gmtime = lambda *_: now
for path in "anthropic/v1/messages", "model/global.anthropic.claude-haiku-4-5-20251001-v1:0/invoke":
    print(gateway.aws_signature("POST", "https://bedrock-runtime.eu-west-1.amazonaws.com/" + path,
        b'{"model":"global.anthropic.claude-haiku-4-5-20251001-v1:0"}', "application/json", "bedrock", "eu-west-1")["Authorization"])`],
  { cwd: project, env });
  assert.deepEqual(stdout.trim().split("\n"), ["420c8a155a01132b5bccdaad00c4e725f57bea9da5e725581b6d2be77405be3a", "bfa522c6b20999ad78323f8ae306dcae614f7e7980094fce301afe9e70d06687"]
    .map(signature => "AWS4-HMAC-SHA256 Credential=AKIDEXAMPLE/20261223/eu-west-1/bedrock/aws4_request, " +
      `SignedHeaders=content-type;host;x-amz-date;x-amz-security-token, Signature=${signature}`));
});

test("Pi's Claude client reaches Bedrock and Vertex AI, and reads the answer while it is written", async () => {
  const ask = await gateway();
  for (const [at, url, model] of [["aws", "/aws/v1/messages", "claude-opus-5-5"], ["vertex", "/v1/projects/p/locations/eu/publishers/anthropic/models/claude-opus-5-5:streamRawPredict", undefined]]) {
    let release;
    secondHalf = new Promise(done => { release = done; });
    const answer = stream({ id: "claude-opus-5-5", api: "anthropic-messages", provider: "company", baseUrl: `http://localhost/${at}`, reasoning: false, input: ["text"], contextWindow: 200_000, maxTokens: 100,
      cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 } }, { messages: [{ role: "user", content: "Hello", timestamp: 0 }] }, { apiKey: "none", maxRetries: 0, fetch: ask.fetch });
    // A gateway that collects the answer never ends this.
    for await (const event of answer) if (event.type === "text_delta") release();
    const { content, errorMessage } = await answer.result();
    assert.deepEqual([errorMessage, content.map(({ text }) => text).join("")], [undefined, "First half, second half."]);
    assert.deepEqual([asked.at(-1).url, JSON.parse(asked.at(-1).body).model], [url, model]);
  }
  secondHalf = undefined;
});

test("behind a sign-on the person is whom its header names", async () => {
  const ask = await gateway({ person_header: "X-Forwarded-Email" }), ada = { "x-forwarded-email": "ada@acme.example" }, before = asked.length;
  for (const path of ["/", "/me", "/wiki/a"]) assert.equal((await ask("GET", path)).status, 401, path);
  assert.equal(asked.length, before);
  assert.deepEqual(JSON.parse((await ask("GET", "/me", ada)).text), { person: "ada@acme.example", email: "ada@acme.example", signed_in: true });
  assert.equal((await ask("GET", "/wiki/a", ada)).status, 200);
});

test("the gateway answers other machines only behind a sign-on, and --try says what is wrong", async () => {
  const run = (...options) => new Promise(done => execFile("python3", ["gateway.py", "test.json", ...options], { cwd: project, env },
    (error, stdout, stderr) => done({ stdout, stderr })));
  await gateway();
  assert.match((await run("--try", "GET", "/wiki/a")).stdout, /^200 text\/plain/);
  assert.equal((await run("--try", "GET", "/llm/a")).stderr, "gateway: GET /llm/a is not among what this workspace may do\n");
  assert.equal((await run("--check")).stdout, "company-model at /llm/v1/chat/completions: answers\n");
  assert.equal(JSON.parse(asked.at(-1).body).model, "company-model");
  // Refusals in the shapes of Anthropic's protocol and of AWS's own, and an error in a stream begun well.
  for (const [status, text, says] of [[400, '{"type":"error","error":{"type":"invalid_request_error","message":"on-demand throughput isn\'t supported"}}', "400  on-demand throughput isn't supported"],
    [403, '{"message":"no access to the model"}', "403  no access to the model"], [404, "<html>", "404  <html>"], [200, 'event: error\ndata: {"type":"error"}\n\n', "200  event: error"]]) {
    refusal = [status, text];
    assert.ok((await run("--check")).stdout.includes(`/llm/ refuses: ${says}`), text);
  }
  refusal = undefined;
  await writeFile(join(project, "keys.env"), "WIKI_TOKEN=\n");
  assert.match((await run("--check")).stdout, /cannot be asked: .*LLM_KEY is empty/);
  assert.match((await run("--try", "GET", "/wiki/a")).stderr, /^gateway: WIKI_TOKEN is empty in keys.env\n$/);
  await writeFile(join(project, "test.json"), JSON.stringify({ ...JSON.parse(await read("test.json")), host: "0.0.0.0" }));
  assert.match((await run()).stderr, /needs person_header/);
});
