// The skills' own commands, run as they are written against stand-ins that answer in the shapes of the
// services' documentation, and what `ask` does with text that is not meant well.
// Needs curl, jq and a POSIX shell (ASK_SHELL, default sh): node demos/company/services/test/ask.test.mjs
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { mkdir, mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { after, before, test } from "node:test";

const skills = resolve(import.meta.dirname, "../skills"), shell = process.env.ASK_SHELL ?? "sh";
const refusal = [403, { message: "no" }];
// METHOD PATH to [status, answer]; a function gets the query and the body, and answers a request the
// service would refuse with a refusal. A string is a text answer.
const services = {
  github: { header: "Authorization: Bearer github-token", routes: {
    "GET repos/acme/orders/issues": q => q.state === "open" ? [200, [{ number: 12, title: "Prices round down" }, { number: 7, title: "a pull request", pull_request: {} }]] : refusal,
    "GET repos/acme/orders/issues/12": () => [200, { title: "Prices round down", state: "open", body: "0.125 becomes 0.12" }],
    "GET repos/acme/orders/issues/12/comments": () => [200, [{ user: { login: "ada" }, body: "Half up, please" }]],
    "POST repos/acme/orders/issues/12/comments": (q, b) => typeof b.body === "string" ? [201, { html_url: "https://github.example/comment" }] : [422, {}],
    "GET repos/acme/orders/pulls": () => [200, [{ number: 7, title: "Round", head: { ref: "fix-rounding" } }]],
    "POST repos/acme/orders/pulls": (q, b) => b.title && b.head && b.base ? [201, { html_url: "https://github.example/pull" }] : [422, {}],
    "GET repos/acme/orders/pulls/7/files": () => [200, [{ filename: "prices.py", patch: "@@ -1 +1 @@" }]],
    "GET repos/acme/orders/pulls/7/comments": () => [200, [{ path: "prices.py", line: 3, user: { login: "ada" }, body: "why?" }]],
    "GET repos/acme/orders/actions/runs": q => q.branch ? [200, { workflow_runs: [{ name: "test", status: "completed", conclusion: "failure" }] }] : refusal,
  } },
  gitlab: { header: "Authorization: Bearer gitlab-token", routes: {
    "GET projects/42": () => [200, { path_with_namespace: "acme/orders", default_branch: "main" }],
    "GET projects/42/issues": q => q.state === "opened" ? [200, [{ iid: 12, title: "Prices round down" }]] : [400, {}],
    "GET projects/42/issues/12": () => [200, { title: "Prices round down", state: "opened", description: "0.125 becomes 0.12" }],
    "GET projects/42/issues/12/notes": () => [200, [{ system: true, author: { username: "ada" }, body: "assigned" }, { system: false, author: { username: "ada" }, body: "Half up" }]],
    "POST projects/42/issues/12/notes": (q, b) => b.body ? [201, { id: 302 }] : [400, {}],
    "GET projects/42/merge_requests": () => [200, [{ iid: 7, title: "Round", source_branch: "fix-rounding" }]],
    "POST projects/42/merge_requests": (q, b) => b.title && b.source_branch && b.target_branch ? [201, { web_url: "https://gitlab.example/mr" }] : [400, {}],
    "GET projects/42/merge_requests/7/diffs": () => [200, [{ new_path: "prices.py", diff: "@@ -1 +1 @@" }]],
    "GET projects/42/pipelines": q => q.ref ? [200, [{ id: 901, status: "failed" }]] : refusal,
    "GET projects/42/pipelines/901/jobs": () => [200, [{ id: 5005, name: "test", status: "failed" }]],
    "GET projects/42/jobs/5005/trace": () => [200, "\u001b[0Krunning\n\u001b[31mFAILED\u001b[0m prices\n"],
  } },
  jira: { routes: {
    "GET search/jql": q => /^project = ORD AND /.test(q.jql) && q.fields ? [200, { issues: [{ key: "ORD-142", fields: { summary: "Round", status: { name: "To Do" } } }], isLast: true }] : [400, { errorMessages: ["unbounded"] }],
    "GET issue/ORD-142": () => [200, { fields: { summary: "Round", status: { name: "To Do" }, description: "Half up", comment: { comments: [{ author: { displayName: "Ada" }, body: "soon" }] } } }],
    "GET issue/ORD-142/transitions": () => [200, { transitions: [{ id: "31", name: "In Progress" }] }],
    "POST issue/ORD-142/transitions": (q, b) => b.transition?.id === "31" ? [204, ""] : [400, {}],
    "POST issue/ORD-142/comment": (q, b) => typeof b.body === "string" ? [201, { id: "10000" }] : [400, {}],
  } },
  confluence: { routes: {
    "GET rest/api/search": q => q.cql && q.limit === "10" ? [200, { results: [{ content: { id: "65601" }, title: "Refunds", lastModified: "2026-11-02" }] }] : [400, {}],
    "GET api/v2/pages/65601": q => q["body-format"] === "storage" ? [200, { title: "Refunds", spaceId: "98306", version: { createdAt: "2026-11-02" }, body: { storage: { value: "<p>30 days</p>" } } }] : [200, { title: "Refunds", body: {} }],
    "POST api/v2/pages": (q, b) => b.spaceId && b.status === "draft" && b.body?.representation === "storage" && b.body.value ? [200, { id: "65700" }] : [400, {}],
  } },
  slack: { routes: {
    "GET conversations.list": () => [200, { ok: true, channels: [{ id: "C024BE91L", name: "orders", is_member: true }, { id: "C1", name: "other", is_member: false }] }],
    "GET conversations.history": q => q.channel === "C024BE91L" ? [200, { ok: true, messages: [{ ts: "2", user: "U1", text: "later" }, { ts: "1", username: "ci", text: "first" }] }] : [200, { ok: false, error: "not_in_channel" }],
    "GET conversations.replies": q => q.channel && q.ts ? [200, { ok: true, messages: [{ user: "U1", text: "later" }] }] : [200, { ok: false }],
    "POST chat.postMessage": (q, b) => b.channel && b.text ? [200, { ok: true, ts: "3" }] : [200, { ok: false, error: "no_text" }],
  } },
  teams: { routes: {
    "POST ": (q, b) => b.type === "message" && b.attachments?.[0]?.content?.body?.[0]?.text ? [202, ""] : [400, {}],
  } },
};

let home, server, received = [];
before(async () => {
  server = createServer(async (request, response) => {
    let sent = "";
    for await (const part of request.setEncoding("utf8")) sent += part;
    const url = new URL(request.url, "http://stand-in"), [, name, ...rest] = url.pathname.split("/");
    const query = Object.fromEntries(url.searchParams), body = sent ? JSON.parse(sent) : undefined;
    received.push({ name, method: request.method, path: rest.join("/"), query, body });
    const { header, routes } = services[name], route = routes[`${request.method} ${rest.join("/")}`];
    const signed = !header || request.headers.authorization === header.replace("Authorization: ", "");
    const typed = request.method === "GET" || request.headers["content-type"] === "application/json";
    const [status, answer] = !signed ? [401, {}] : !typed ? [415, {}] : route ? route(query, body) : [404, { message: "Not Found" }];
    response.writeHead(status).end(typeof answer === "string" ? answer : JSON.stringify(answer));
  });
  await new Promise(done => server.listen(0, "127.0.0.1", done));
  home = await mkdtemp(join(tmpdir(), "ask-"));
  await mkdir(join(home, ".config/services"), { recursive: true });
  await mkdir(join(home, "bin"));
  await writeFile(join(home, "bin/ask"), `#!/bin/sh\nexec ${shell} ${join(skills, "services/ask")} "$@"\n`, { mode: 0o755 });
  for (const [name, { header }] of Object.entries(services)) {
    await writeFile(join(home, ".config/services", name), `http://127.0.0.1:${server.address().port}/${name}\n${header ? `${header}\n` : ""}`);
  }
  for (const name of ["comment.md", "comment.txt", "pull.md", "message.txt", "page.html"]) {
    await writeFile(join(home, name), `A "${name}" & more\nsecond line 100% \\n\n`);
  }
});
after(async () => {
  server.close();
  await rm(home, { recursive: true });
});

// Not spawnSync: the stand-ins answer from this process.
function run(command, ...values) {
  received = [];
  return new Promise(done => {
    const child = spawn(shell, ["-c", command, "sh", ...values], { cwd: home, env: { ...process.env, HOME: home, PATH: `${home}/bin:${process.env.PATH}` }, stdio: ["ignore", "pipe", "pipe"] });
    let out = "", errors = "";
    child.stdout.setEncoding("utf8").on("data", part => { out += part; });
    child.stderr.setEncoding("utf8").on("data", part => { errors += part; });
    child.on("close", status => done({ status, out, errors }));
  });
}

for (const [name, { routes }] of Object.entries(services)) {
  test(`${name}: every command the skill shows does what it says`, async () => {
    const commands = (await readFile(join(skills, name, "SKILL.md"), "utf8")).split("\n").filter(line => line.startsWith("    ask ")).map(line => line.trim());
    const asked = new Set();
    for (const command of commands) {
      const { status, out, errors } = await run(command);
      assert.deepEqual([status, errors], [0, ""], command);
      assert.equal(received.length, 1, command);
      const { method, path } = received[0], silent = method === "POST" && routes[`${method} ${path}`]({}, { transition: { id: "31" }, type: "message", attachments: [{ content: { body: [{ text: "x" }] } }] })[1] === "";
      if (!silent) assert.match(out, /\S/, command);
      assert.doesNotMatch(out, /\bnull\b|\u001b/, command);
      asked.add(`${method} ${path}`);
    }
    assert.deepEqual([...asked].sort(), Object.keys(routes).sort(), "the stand-in answers what the skill asks, and no more");
  });
}

test("a text arrives as it was written, whatever is in it", async () => {
  const text = "@ada `id` $(id) \"a\" 'b' \\n & = ? # % ü 日本\nsecond";
  assert.equal((await run('ask slack POST chat.postMessage channel=C1 text="$1"', text)).status, 0);
  assert.deepEqual(received[0].body, { channel: "C1", text });
  await run('ask jira search/jql jql="$1" fields=summary', `project = ORD AND ${text}`);
  assert.deepEqual(received[0].query, { jql: `project = ORD AND ${text}`, fields: "summary" });
  await run("ask slack POST chat.postMessage channel=C1 text@=message.txt");
  assert.equal(received[0].body.text, await readFile(join(home, "message.txt"), "utf8"));
});

test("a refusal is a failure, on standard error, with the service's own words", async () => {
  for (const [command, words] of [
    ["ask github repos/acme/secret", /answered 404[^]*Not Found/],
    ["ask jira search/jql jql=x fields=summary", /answered 400[^]*unbounded/],
    ["ask slack conversations.history channel=C9", /refused[^]*not_in_channel/],
  ]) {
    const { status, out, errors } = await run(command);
    assert.deepEqual([status, out], [22, ""], command);
    assert.match(errors, words);
  }
});

test("nothing is sent when the command is wrong", async () => {
  for (const command of ["ask", "ask nosuch x", "ask jira issue/ORD-1 fields", "ask slack POST chat.postMessage text@=no-such-file", "ask jira POST x transition:='{'"]) {
    const { status, errors } = await run(command);
    assert.equal(status, 2, `${command}: ${errors}`);
    assert.deepEqual(received, [], command);
  }
});
