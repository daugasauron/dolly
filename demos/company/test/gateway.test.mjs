// The gateway (gateway.py) in front of the stand-ins, asked as a page's fetch asks: what the engineering
// example lists is passed on with the service's key, everything else is refused before any service hears of it.
import assert from "node:assert/strict";
import { execFile } from "node:child_process";
import { mkdtemp, mkdir, readFile, rm, writeFile } from "node:fs/promises";
import { request } from "node:http";
import { connect } from "node:net";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { promisify } from "node:util";
import { after, before, test } from "node:test";
import { company } from "./company.mjs";

let running, folder, origin, port;
before(async () => {
  folder = await mkdtemp(join(tmpdir(), "dolly-company-"));
  await mkdir(join(folder, "site"));
  await writeFile(join(folder, "site/index.html"), "<!doctype html><title>Site</title>");
  running = await company({ example: "engineering", folder, site: join(folder, "site"), personHeader: "X-Person" });
  origin = running.gateway;
  port = new URL(origin).port;
});
after(async () => {
  running?.close();
  await rm(folder, { recursive: true, force: true });
});

// One request, its path sent as it is written: fetch() would tidy it.
const ask = (path, { method = "GET", headers = {}, body } = {}) => new Promise((done, reject) => {
  const sent = request({ host: "127.0.0.1", port, path, method, agent: false,
    headers: { "x-person": "Ada Lind <ada@corp.example>", "sec-fetch-site": "same-origin", "sec-fetch-mode": "cors", ...headers } }, async answer => {
    let text = "";
    for await (const part of answer) text += part;
    done({ status: answer.statusCode, headers: answer.headers, text });
  }).on("error", reject);
  sent.end(body);
});
const json = value => ({ method: "POST", headers: { "content-type": "application/json", "content-length": Buffer.byteLength(JSON.stringify(value)) }, body: JSON.stringify(value) });

test("the site and who signed in, to a signed-in person alone, isolated and framed by no other site", async () => {
  const site = await ask("/");
  assert.equal(site.status, 200);
  assert.equal(site.headers["cross-origin-opener-policy"], "same-origin");
  assert.equal(site.headers["cross-origin-embedder-policy"], "require-corp");
  assert.match(site.headers["content-security-policy"], /connect-src|default-src 'self'/);
  assert.deepEqual(JSON.parse((await ask("/me")).text), { person: "Ada Lind <ada@corp.example>" });
  for (const path of ["/", "/me", "/jira/rest/api/2/issue/ORD-140"]) assert.equal((await ask(path, { headers: { "x-person": "" } })).status, 401, path);
});

test("a ticket is found, read, commented and moved, with the key the caller never sent", async () => {
  const found = await ask(`/jira/rest/api/2/search/jql?fields=summary&jql=${encodeURIComponent('project = ORD AND status = "To Do" ORDER BY updated')}`);
  assert.deepEqual(JSON.parse(found.text).issues.map(({ key }) => key), ["ORD-142", "ORD-140"]);
  assert.equal((await ask("/jira/rest/api/2/issue/ORD-140/comment", json({ body: "On it." }))).status, 201);
  assert.equal((await ask("/jira/rest/api/2/issue/ORD-140/transitions", json({ transition: { id: "12" } }))).status, 204);
  const { fields } = JSON.parse((await ask("/jira/rest/api/2/issue/ORD-140")).text);
  assert.equal(fields.status.name, "In Progress");
  assert.equal(fields.comment.comments.at(-1).body, "On it.");
});

test("a branch is pushed and a pull request opened; main takes no push", async () => {
  const clone = join(folder, "clone"), isolated = { env: { ...process.env, GIT_CONFIG_GLOBAL: "/dev/null", GIT_CONFIG_SYSTEM: "/dev/null", GIT_TERMINAL_PROMPT: "0" } };
  const git = (...args) => promisify(execFile)("git", ["-c", "http.extraHeader=Sec-Fetch-Site: same-origin", "-c", "http.extraHeader=X-Person: Ada",
    "-c", "user.name=Ada", "-c", "user.email=ada@corp.example", ...args], isolated);
  await git("clone", "-q", `${origin}/git/acme/orders-service.git`, clone);
  await git("-C", clone, "commit", "-q", "--allow-empty", "-m", "ORD-140: Nothing yet");
  await git("-C", clone, "push", "-q", "origin", "HEAD:refs/heads/fix/ord-140");
  await assert.rejects(git("-C", clone, "push", "-q", "origin", "HEAD:refs/heads/main"), /main is protected/);
  const pull = { title: "ORD-140", head: "fix/ord-140", base: "main" };
  assert.equal((await ask("/github/repos/acme/orders-service/pulls", json(pull))).status, 201);
  assert.equal((await ask("/github/repos/acme/orders-service/pulls", json({ ...pull, head: "not-pushed" }))).status, 422);
});

test("what the configuration does not list is refused, and so is a path written to be read otherwise", async () => {
  const heard = running.heard().length;
  assert.ok(heard > 0, "what a service is asked would not be seen");
  for (const [method, path] of [["GET", "/jira/rest/api/2/user?accountId=1"], ["POST", "/jira/rest/api/2/issue/ORD-140"], ["GET", "/llm/v1/models"],
    ["POST", "/github/repos/acme/orders-service/pulls/1/merge"], ["GET", "/github/repos/other/secret"], ["GET", "/github/user"],
    ["GET", "/github/repos/acme/../../user"], ["GET", "/github/repos/acme/%2e%2e/%2e%2e/user"], ["GET", "/github/repos/acme/..;/..;/user"],
    ["GET", "/github/repos/acme//x"], ["GET", "/git/other/repo.git/info/refs?service=git-upload-pack"], ["POST", "/me"], ["POST", "/"]]) {
    const answer = await ask(path, { method });
    assert.equal(answer.status, 403, `${method} ${path}`);
    assert.match(answer.text, /refused_by/);
  }
  assert.ok((await ask("/jira/rest/api/2/issue/ORD-140", { method: "DELETE" })).status >= 400);
  assert.equal(running.heard().length, heard, "a service was asked");
});

test("only the workspace's own page may ask: no other site, no opened tab", async () => {
  for (const headers of [{ "sec-fetch-site": "cross-site" }, { "sec-fetch-site": "same-site" }, { "sec-fetch-site": "none" }, { "sec-fetch-mode": "navigate" }])
    assert.equal((await ask("/jira/rest/api/2/issue/ORD-140", { headers })).status, 403, JSON.stringify(headers));
});

test("a body that hides a second request ends the connection", async () => {
  const hidden = "GET /me HTTP/1.1\r\nHost: x\r\nX-Person: Mallory\r\n\r\n";
  for (const head of [`GET /me HTTP/1.1\r\nHost: x\r\nX-Person: Ada\r\nContent-Length: ${hidden.length}\r\n\r\n`,
    "POST /llm/v1/chat/completions HTTP/1.1\r\nHost: x\r\nX-Person: Ada\r\nSec-Fetch-Site: same-origin\r\nTransfer-Encoding: chunked\r\n\r\n"]) {
    const text = await new Promise((done, reject) => {
      let all = "";
      connect(port, "127.0.0.1").on("data", bytes => { all += bytes; }).on("close", () => done(all)).on("error", reject).write(head + hidden);
    });
    assert.match(text, /^HTTP\/1.1 400/);
    assert.doesNotMatch(text, /Mallory/);
  }
});

test("each request is a line of the log, with the person", async () => {
  const lines = running.log().trim().split("\n").filter(line => line.startsWith("{")).map(line => JSON.parse(line));
  assert.ok(lines.some(({ person, asked, status }) => person.startsWith("Ada Lind") && asked === "POST /jira/rest/api/2/issue/ORD-140/transitions" && status === 204));
  assert.ok(lines.some(({ asked, status }) => asked === "GET /github/user" && status === 403));
});

test("no key is in what the example's site is built from", async () => {
  const example = join(import.meta.dirname, "../engineering");
  for (const file of ["Dollyfile-engineering", "public/main.mjs", ...["jira", "github", "confluence"].map(name => `public/skills/${name}/SKILL.md`)])
    assert.doesNotMatch(await readFile(join(example, file), "utf8"), /standin|_TOKEN|_KEY/, file);
});
