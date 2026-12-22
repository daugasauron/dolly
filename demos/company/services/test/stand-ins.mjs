// Stand-ins that answer what the skills ask in the shapes of the services' documentation.
import { readFile } from "node:fs/promises";
import { createServer } from "node:http";
import { join, resolve } from "node:path";

export const skills = resolve(import.meta.dirname, "../skills");
const refusal = [403, { message: "no" }];
// METHOD PATH to [status, answer]; a function gets the query and the body, and answers a request the
// service would refuse with a refusal. A string is a text answer.
export const services = {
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

// Each service at http://127.0.0.1:PORT/NAME, for a browser too; received() empties what was asked;
// more has routes by service, beside those the skills ask.
export async function standIns(more = {}) {
  let requests = [];
  const cors = { "access-control-allow-origin": "*", "access-control-allow-headers": "authorization, content-type", "access-control-allow-methods": "GET, POST" };
  const server = createServer(async (request, response) => {
    if (request.method === "OPTIONS") return response.writeHead(204, cors).end();
    let sent = "";
    for await (const part of request.setEncoding("utf8")) sent += part;
    const url = new URL(request.url, "http://stand-in"), [, name, ...rest] = url.pathname.split("/");
    const query = Object.fromEntries(url.searchParams), body = sent ? JSON.parse(sent) : undefined;
    requests.push({ asked: `${request.method} ${rest.join("/")}`, query, body });
    const { header, routes } = services[name], route = { ...routes, ...more[name] }[`${request.method} ${rest.join("/")}`];
    const signed = !header || request.headers.authorization === header.replace("Authorization: ", "");
    const typed = request.method === "GET" || request.headers["content-type"] === "application/json";
    const [status, answer] = !signed ? [401, {}] : !typed ? [415, {}] : route ? route(query, body) : [404, { message: "Not Found" }];
    response.writeHead(status, cors).end(typeof answer === "string" ? answer : JSON.stringify(answer));
  });
  await new Promise(done => server.listen(0, "127.0.0.1", done));
  return { server, origin: `http://127.0.0.1:${server.address().port}`, received: () => requests.splice(0) };
}

// The commands a service's skill shows, and the files they read.
export const commands = async name => (await readFile(join(skills, name, "SKILL.md"), "utf8")).split("\n")
  .filter(line => line.startsWith("    ask ")).map(line => line.trim());
export const files = Object.fromEntries(["comment.md", "comment.txt", "pull.md", "message.txt", "page.html"]
  .map(name => [name, `A "${name}" & more\nsecond line 100% \\n\n`]));
// What a service's file in ~/.config/services says.
export const configuration = (origin, name) => `${origin}/${name}\n${services[name].header ? `${services[name].header}\n` : ""}`;
