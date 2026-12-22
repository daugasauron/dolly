// docs/company.md's files, taken out of it by its own command as a customer's agent does: the recipe
// is one the parser takes, and the gateway passes on what its configuration lists, with the
// service's key, for the page of a signed-in person alone.
import assert from "node:assert/strict";
import { execFile, execFileSync, spawn } from "node:child_process";
import { Agent, createServer, request } from "node:http";
import { connect } from "node:net";
import { mkdtemp, mkdir, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import { inspectDollyfile } from "../site/dollyfile-view.mjs";

const guide = new URL("../docs/company.md", import.meta.url).pathname;
const project = await mkdtemp(join(tmpdir(), "dolly-company-"));
test.after(() => rm(project, { recursive: true }));
const [, extract] = /^node -e '\n([^]*?)' GUIDE NAME$/m.exec(await readFile(guide, "utf8"));
const written = execFileSync("node", ["-e", extract, guide, "bolt-desk"], { cwd: project, encoding: "utf8" }).trim().split("\n");
const read = file => readFile(join(project, file), "utf8");

// The service: what it was asked, and with which key.
const asked = [];
const service = createServer((incoming, response) => {
  const chunks = [];
  incoming.on("data", chunk => chunks.push(chunk)).on("end", () => {
    const { authorization, cookie } = incoming.headers;
    asked.push({ method: incoming.method, url: incoming.url, authorization, key: incoming.headers["api-key"], cookie, body: Buffer.concat(chunks).toString() });
    if (incoming.url === "/wiki/nothing") return response.writeHead(204).end();
    if (incoming.url === "/wiki/away") return response.writeHead(302, { location: `http://127.0.0.1:${service.address().port}/taken` }).end();
    response.writeHead(200, { "content-type": "text/plain", "set-cookie": "secret=1" }).end("answered");
  });
});
await new Promise(done => service.listen(0, "127.0.0.1", done));
test.after(() => service.close());

async function gateway(changes = {}) {
  const free = createServer();
  await new Promise(done => free.listen(0, "127.0.0.1", done));
  const { port } = free.address(), address = `http://localhost:${port}`, to = `http://127.0.0.1:${service.address().port}`;
  await new Promise(done => free.close(done));
  const configuration = JSON.parse(await read("gateway.json"));
  for (const entry of configuration.services) entry.to = `${to}${entry.at}`;
  configuration.services.push({ at: "/azure/", to: `${to}/azure/`, header: ["api-key", "$LLM_KEY"], allow: ["POST x"] },
    { at: "/token/", to: `${to}/token/`, bearer_command: ["echo", "printed"], allow: ["GET x"] },
    { at: "/teams/", to: "$HOOK", allow: ["POST "] });
  await writeFile(join(project, "test.json"), JSON.stringify({ ...configuration, address, port, ...changes }));
  await writeFile(join(project, "keys.env"), `# keys\nLLM_KEY=llm=key\nWIKI_TOKEN=wiki-key\nGITHUB_TOKEN=git-key\nHOOK=${to}/secret-hook\n`);
  await mkdir(join(project, "bolt-desk"), { recursive: true });
  await writeFile(join(project, "bolt-desk/index.html"), "the page");
  const child = spawn("python3", ["gateway.py", "test.json"], { cwd: project, stdio: ["ignore", "pipe", "inherit"] });
  test.after(() => child.kill());
  await new Promise((done, failed) => { child.stdout.once("data", done); child.once("exit", failed); });
  // One connection for all, as a browser keeps it. fetch() sets Host and Sec-Fetch-* itself; a browser's are given here.
  const agent = new Agent({ keepAlive: true, maxSockets: 1 });
  test.after(() => agent.destroy());
  const ask = (method, path, headers = {}, body) => new Promise((done, failed) => request({ host: "127.0.0.1", port, method, path,
    agent, headers: { host: `localhost:${port}`, "sec-fetch-site": "same-origin", "sec-fetch-mode": "cors", ...headers } }, response => {
    let text = "";
    response.setEncoding("utf8").on("data", part => { text += part; }).on("end", () => done({ status: response.statusCode, headers: response.headers, text }));
  }).on("error", failed).end(body));
  // TEXT as it is on a connection of its own, which the client ends once it is quiet: all that comes back.
  ask.raw = text => new Promise((done, failed) => {
    let all = "";
    const socket = connect(port, "127.0.0.1", () => socket.write(text));
    socket.setTimeout(500, () => socket.end()).setEncoding("utf8").on("data", part => { all += part; }).on("close", () => done(all)).on("error", failed);
  });
  ask.host = `localhost:${port}`;
  return ask;
}
test("the recipe declares what the guide says", async () => {
  assert.equal(written.length, 11);
  const { image, httpPolicy, entry } = inspectDollyfile(await read("Dollyfile-bolt-desk"), "Dollyfile-bolt-desk");
  assert.equal(image, "bolt-desk");
  assert.deepEqual(entry, ["/bin/foreground", "/usr/bin/cher", "workspace"]);
  const { address, site, services } = JSON.parse(await read("gateway.json"));
  assert.equal(site, "bolt-desk");
  for (const { origin, path, pathPrefix, credentialHeaders } of httpPolicy.rules) {
    assert.equal(origin, address);
    assert.ok(services.some(({ at }) => (path ?? pathPrefix).startsWith(at)), "a row for a path the gateway does not serve");
    assert.ok(!credentialHeaders.includes("authorization"), "the sandbox has no key to send");
  }
  execFileSync("node", ["--check", join(project, "check.mjs")]);
  execFileSync("node", ["--check", join(project, "public/main.mjs")]);
});

test("the gateway passes on what is listed, with the service's key", async () => {
  const ask = await gateway();
  const model = await ask("POST", "/llm/v1/chat/completions", { cookie: "sign-on=1", authorization: "Bearer another's" }, "{}");
  assert.deepEqual([model.status, model.text, model.headers["set-cookie"]], [200, "answered", undefined]);
  assert.match(model.headers["content-security-policy"], /^sandbox;/);
  assert.deepEqual(asked.at(-1), { method: "POST", url: "/llm/v1/chat/completions", authorization: "Bearer llm=key", key: undefined, cookie: undefined, body: "{}" });
  const page = await ask("GET", "/");
  assert.deepEqual([page.text, page.headers["cross-origin-opener-policy"], page.headers["cross-origin-embedder-policy"]], ["the page", "same-origin", "require-corp"]);
  assert.match(page.headers["content-security-policy"], /^default-src 'self'; script-src /);
  await ask("GET", "/git/acme/shop.git/info/refs?service=git-upload-pack");
  assert.deepEqual([asked.at(-1).url, asked.at(-1).authorization], ["/git/acme/shop.git/info/refs?service=git-upload-pack", `Basic ${btoa("x-access-token:git-key")}`]);
  await ask("POST", "/azure/x", {}, "{}");
  assert.deepEqual([asked.at(-1).key, asked.at(-1).authorization], ["llm=key", undefined]);
  await ask("GET", "/token/x");
  assert.equal(asked.at(-1).authorization, "Bearer printed");
  await ask("POST", "/teams/", {}, "{}");
  assert.equal(asked.at(-1).url, "/secret-hook");
  assert.equal((await ask("GET", "/wiki/away")).status, 302);
  assert.equal(asked.at(-1).url, "/wiki/away", "the redirect was not followed");
});

test("the gateway refuses the rest and asks no service", async () => {
  const ask = await gateway(), before = asked.length;
  for (const [method, path, headers] of [
    ["GET", "/llm/v1/models"], ["POST", "/wiki/index.md"], ["DELETE", "/wiki/index.md"], ["GET", "/git/other/shop.git/info/refs"],
    ["GET", "/wiki/../llm/x"], ["GET", "/wiki/%2e%2e/x"], ["GET", "/wiki/..;/x"], ["GET", "/wiki//x"], ["POST", "/elsewhere"],
    ["GET", "/wiki/a", { "sec-fetch-site": "cross-site" }], ["GET", "/wiki/a", { "sec-fetch-mode": "navigate" }], ["GET", "/wiki/a", { host: "evil.example" }],
  ]) {
    const answer = await ask(method, path, headers, method === "POST" ? "x".repeat(1 << 20) : undefined);
    assert.equal(answer.status, 403, `${method} ${path} ${JSON.stringify(headers)}: ${answer.text}`);
    assert.equal(JSON.parse(answer.text).refused_by, "gateway");
  }
  assert.equal(asked.length, before);
});

test("an answer without a body is followed by nothing, which a browser would take for the next answer", async () => {
  const ask = await gateway();
  const all = await ask.raw(`GET /wiki/nothing HTTP/1.1\r\nHost: ${ask.host}\r\nSec-Fetch-Site: same-origin\r\nSec-Fetch-Mode: cors\r\n\r\n`);
  assert.match(all, /^HTTP\/1\.1 204 /);
  assert.ok(all.endsWith("\r\n\r\n") && !/transfer-encoding|\r\n\r\n./is.test(all), JSON.stringify(all));
});

test("a request hidden in another's body is never answered: it would name any person", async () => {
  const ask = await gateway({ person_header: "X-Person" }), hidden = `GET /me HTTP/1.1\r\nHost: ${ask.host}\r\nX-Person: mallory@acme.example\r\n\r\n`;
  const headers = `Host: ${ask.host}\r\nX-Person: ada@acme.example\r\nSec-Fetch-Site: same-origin\r\n`;
  for (const head of [`GET /me HTTP/1.1\r\n${headers}Content-Length: ${hidden.length}\r\n\r\n`, `HEAD /me HTTP/1.1\r\n${headers}Content-Length: ${hidden.length}\r\n\r\n`,
    `POST /llm/v1/chat/completions HTTP/1.1\r\n${headers}Transfer-Encoding: chunked\r\n\r\n`, `POST /llm/v1/chat/completions HTTP/1.1\r\n${headers}Content-Length: -1\r\n\r\n`])
    assert.doesNotMatch(await ask.raw(head + hidden), /mallory/, head);
});

test("behind a sign-on the person is whom its header names", async () => {
  const ask = await gateway({ person_header: "X-Forwarded-Email" }), ada = { "x-forwarded-email": "ada@acme.example" }, before = asked.length;
  for (const path of ["/", "/me", "/wiki/a"]) assert.equal((await ask("GET", path)).status, 401, path);
  assert.equal(asked.length, before);
  assert.deepEqual(JSON.parse((await ask("GET", "/me", ada)).text), { person: "ada@acme.example", email: "ada@acme.example" });
  assert.equal((await ask("GET", "/wiki/a", ada)).status, 200);
});

test("the gateway answers other machines only behind a sign-on, and --try says what is wrong", async () => {
  const run = (...options) => new Promise(done => execFile("python3", ["gateway.py", "test.json", ...options], { cwd: project },
    (error, stdout, stderr) => done({ stdout, stderr })));
  await gateway();
  assert.match((await run("--try", "GET", "/wiki/a")).stdout, /^200 text\/plain/);
  assert.equal((await run("--try", "GET", "/llm/a")).stderr, "gateway: GET /llm/a is not among what this workspace may do\n");
  await writeFile(join(project, "keys.env"), "WIKI_TOKEN=\n");
  assert.match((await run("--try", "GET", "/wiki/a")).stderr, /^gateway: WIKI_TOKEN is empty in keys.env\n$/);
  await writeFile(join(project, "test.json"), JSON.stringify({ ...JSON.parse(await read("test.json")), host: "0.0.0.0" }));
  assert.match((await run()).stderr, /needs person_header/);
});
