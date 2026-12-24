// Corp's tracker and model gateway against a compromised sandbox and against another site's page.
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { copyFile, mkdtemp } from "node:fs/promises";
import { createServer, request } from "node:http";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { test } from "node:test";

const company = resolve(import.meta.dirname, ".."), page = "http://127.0.0.1:9108";

// A service on a free port until the test ends: its port, from its first line.
async function serve(t, name, ...args) {
  const child = spawn("python3", [join(company, name), ...args], { env: { ...process.env, PYTHONUNBUFFERED: "1", CORP_PORT: "0", CORP_ORIGINS: page } });
  t.after(() => child.kill());
  child.stderr.resume();
  const [line] = await new Promise((done, failed) => {
    child.stdout.once("data", data => done([String(data)]));
    child.once("exit", status => failed(new Error(`${name} ended with ${status}`)));
  });
  return /127\.0\.0\.1:(\d+)/.exec(line)[1];
}
const ask = (port, method, path, headers = {}, body = "") => new Promise((done, failed) => {
  const asked = request({ host: "127.0.0.1", port, method, path, headers: { "content-length": Buffer.byteLength(body), ...headers } }, async answer => {
    const chunks = [];
    for await (const chunk of answer) chunks.push(chunk);
    done({ status: answer.statusCode, text: Buffer.concat(chunks).toString() });
  });
  asked.on("error", failed).end(body);
});
async function tracker(t) {
  const state = join(await mkdtemp(join(tmpdir(), "dolly-tracker-")), "tasks.json");
  await copyFile(join(company, "seed/tasks.json"), state);
  return serve(t, "tracker.py", state);
}

test("markup the sandbox writes into a task is text on the task's page", async t => {
  const port = await tracker(t), markup = "<img src=x onerror=alert(1)>";
  assert.equal((await ask(port, "POST", "/api/tasks/ORD-142/comments", { origin: page }, JSON.stringify({ author: markup, body: markup }))).status, 201);
  assert.equal((await ask(port, "POST", "/api/tasks/ORD-142/status", { origin: page }, JSON.stringify({ author: markup, status: "review" }))).status, 200);
  const { text } = await ask(port, "GET", "/tasks/ORD-142");
  assert.equal(text.includes("<img"), false);
  assert.equal(text.split("&lt;img").length - 1, 3);
});

test("another site's page changes nothing, a program without an origin works", async t => {
  const port = await tracker(t), comment = JSON.stringify({ author: "pi", body: "hello" });
  for (const origin of ["https://elsewhere.example", "null"]) {
    assert.equal((await ask(port, "POST", "/api/tasks/ORD-142/comments", { origin, "content-type": "text/plain" }, comment)).status, 403);
  }
  assert.equal((await ask(port, "GET", "/api/tasks/ORD-142")).text.includes("hello"), false);
  assert.equal((await ask(port, "POST", "/api/tasks/ORD-142/comments", {}, comment)).status, 201);
});

test("the gateway spends for its page alone, and sends no key of the sandbox's on", async t => {
  const seen = [];
  const provider = createServer((asked, answer) => {
    seen.push(asked.headers);
    asked.resume().on("end", () => answer.end("{}"));
  });
  await new Promise(done => provider.listen(0, "127.0.0.1", done));
  t.after(() => provider.close());
  const port = await serve(t, "gateway.py", "--model-url", `http://127.0.0.1:${provider.address().port}/`);
  const headers = { authorization: "Bearer attacker", "x-api-key": "attacker" };
  assert.equal((await ask(port, "POST", "/v1/chat/completions", { ...headers, origin: "https://elsewhere.example" }, "{}")).status, 403);
  assert.equal(seen.length, 0);
  assert.equal((await ask(port, "POST", "/v1/chat/completions", { ...headers, origin: page }, "{}")).status, 200);
  assert.equal(JSON.stringify(seen).includes("attacker"), false);
});
