// The examples as they are written: each recipe parses, its rows admit what its gateway lists and the
// gateway lists only services the rows reach; its gateway, the guide's, passes the example's work on to the stand-ins and no more; finance's
// reconcile.py pairs what it should (reconcile_test.py).
import assert from "node:assert/strict";
import { execFile, execFileSync, spawnSync } from "node:child_process";
import { cp, mkdtemp, mkdir, readFile, rm, writeFile } from "node:fs/promises";
import { request } from "node:http";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { promisify } from "node:util";
import { DollyHttpPolicy } from "../../../page/http-policy.mjs";
import { inspectDollyfile } from "../../../site/dollyfile-view.mjs";
import { company, freePort } from "./company.mjs";
import { edits } from "./engineering-story.mjs";

const here = join(import.meta.dirname, "..");
// A path each pattern of the gateways stands for.
const sample = pattern => pattern.replace(/^\w+ /, "").replace("[\\w-]+", "web-shop").replace("(upload|receive)", "upload").replace("\\.git", ".git")
  .replace("(search/jql|issue/[A-Z]+-\\d+(/transitions)?)", "issue/ORD-1").replace("(search/jql|issue/(SUP|ORD)-\\d+)", "issue/SUP-1")
  .replace("[A-Z]+-\\d+", "ORD-1").replace("(comment|transitions)", "comment").replace("\\d+", "1").replace(".+", "web-shop");

for (const example of ["engineering", "support", "finance", "people"]) {
  test(`${example}: the recipe's rows and the gateway's list are of the same requests`, async () => {
    const recipe = inspectDollyfile(await readFile(join(here, example, `Dollyfile-${example}`), "utf8"), example);
    const { services } = JSON.parse(await readFile(join(here, example, "gateway.json"), "utf8"));
    const policy = new DollyHttpPolicy(recipe.httpPolicy);
    for (const { at, allow } of services) for (const pattern of allow) {
      const path = sample(pattern);
      assert.doesNotMatch(path, /[\\()[\]+*]/, `${pattern} has no sample`);
      policy.authorize(new URL(`http://localhost:9120${at}${path}`), pattern.split(" ")[0], new Headers(), 0);
    }
    for (const { origin, path = "", pathPrefix = path } of recipe.httpPolicy.rules) {
      assert.equal(origin, "http://localhost:9120");
      assert.ok(services.some(({ at }) => pathPrefix.startsWith(at)), pathPrefix);
    }
  });
}

async function running(example, use) {
  const folder = await mkdtemp(join(tmpdir(), "dolly-company-"));
  await mkdir(join(folder, "site"));
  await writeFile(join(folder, "site/index.html"), "");
  const port = await freePort(), at = await company({ example, folder, site: join(folder, "site"), port });
  const headers = { host: at.host, "sec-fetch-site": "same-origin", "sec-fetch-mode": "cors" };
  // fetch() sets its own Host and Sec-Fetch-Mode; a browser's are given here.
  const ask = (path, method = "GET", body) => new Promise((done, failed) => request({ host: "127.0.0.1", port, path, method, headers: { ...headers,
    ...body ? { "content-type": "application/json", "content-length": Buffer.byteLength(JSON.stringify(body)) } : {} } }, async answer => {
    let text = "";
    for await (const part of answer) text += part;
    done({ status: answer.statusCode, text });
  }).on("error", failed).end(body && JSON.stringify(body)));
  try {
    await use(ask, { folder, port, host: at.host, log: at.log });
  } finally {
    at.close();
    await rm(folder, { recursive: true, force: true });
  }
}

test("engineering: a ticket is read, moved and commented, a branch pushed and its pull request opened; main takes no push", () => running("engineering", async (ask, { folder, port, host, log }) => {
  const found = await ask(`/jira/rest/api/2/search/jql?fields=summary&jql=${encodeURIComponent("project = ORD AND statusCategory != Done AND status = \"To Do\" ORDER BY updated DESC")}`);
  assert.deepEqual(JSON.parse(found.text).issues.map(({ key }) => key), ["ORD-142", "ORD-140"]);
  assert.equal((await ask("/jira/rest/api/2/issue/ORD-140/comment", "POST", { body: "On it." })).status, 201);
  assert.equal((await ask("/jira/rest/api/2/issue/ORD-140/transitions", "POST", { transition: { id: "12" } })).status, 204);
  const { fields } = JSON.parse((await ask("/jira/rest/api/2/issue/ORD-140")).text);
  assert.deepEqual([fields.status.name, fields.comment.comments.at(-1).body], ["In Progress", "On it."]);
  const clone = join(folder, "clone"), git = (...args) => promisify(execFile)("git", ["-c", "http.extraHeader=Sec-Fetch-Site: same-origin",
    "-c", `http.extraHeader=Host: ${host}`, "-c", "user.name=Ada", "-c", "user.email=ada@corp.example", ...args],
  { env: { ...process.env, GIT_CONFIG_GLOBAL: "/dev/null", GIT_CONFIG_SYSTEM: "/dev/null", GIT_TERMINAL_PROMPT: "0" } });
  await git("clone", "-q", `http://127.0.0.1:${port}/git/acme/orders-service.git`, clone);
  await git("-C", clone, "commit", "-q", "--allow-empty", "-m", "ORD-140: Nothing yet");
  await git("-C", clone, "push", "-q", "origin", "HEAD:refs/heads/fix/ord-140");
  await assert.rejects(git("-C", clone, "push", "-q", "origin", "HEAD:refs/heads/main"), /main is protected/);
  const pull = { title: "ORD-140", head: "fix/ord-140", base: "main" };
  assert.equal((await ask("/github/repos/acme/orders-service/pulls", "POST", pull)).status, 201);
  assert.equal((await ask("/github/repos/acme/orders-service/pulls", "POST", { ...pull, head: "not-pushed" })).status, 422);
  const page = await fetch(JSON.parse((await ask("/github/repos/acme/orders-service/pulls/1")).text).html_url);
  assert.match(await page.text(), /<h1>ORD-140 #1<\/h1>/);
  for (const [method, path] of [["POST", "/github/repos/acme/orders-service/pulls/1/merge"], ["GET", "/github/repos/other/secret"], ["POST", "/jira/rest/api/2/issue/ORD-140"]])
    assert.equal((await ask(path, method)).status, 403, `${method} ${path}`);
  assert.match(log(), /"person": "Ada Lind <ada@corp\.example>", "asked": "POST \/github\/repos\/acme\/orders-service\/pulls", "status": 201/);
}));

test("support and people read their tickets and pages, and can write nothing", async () => {
  await running("support", async ask => {
    assert.match((await ask("/jira/rest/api/2/issue/SUP-311")).text, /Charged twice/);
    assert.match((await ask("/confluence/wiki/api/v2/pages/5001?body-format=storage")).text, /reserves the amount/);
    for (const [method, path] of [["POST", "/jira/rest/api/2/issue/SUP-311/comment"], ["GET", "/jira/rest/api/2/issue/HR-1"]]) assert.equal((await ask(path, method)).status, 403, path);
  });
  await running("people", async ask => {
    assert.match((await ask("/confluence/wiki/api/v2/pages/6001?body-format=storage")).text, /24 weeks/);
    assert.equal((await ask("/confluence/wiki/api/v2/pages", "POST")).status, 403);
    assert.equal((await ask("/jira/rest/api/2/issue/SUP-311")).status, 404);
  });
});

test("engineering's scripted change is a real one: its edits apply, and only with them its tests pass", async () => {
  const folder = await mkdtemp(join(tmpdir(), "dolly-company-")), run = () => spawnSync("python3", ["-B", "-m", "unittest", "discover", "-s", "tests"], { cwd: folder, encoding: "utf8" });
  try {
    await cp(join(here, "../personas/company/seed/orders-service"), folder, { recursive: true });
    const apply = async path => {
      let text = await readFile(join(folder, path), "utf8");
      for (const { oldText, newText } of edits[path]) {
        assert.equal(text.split(oldText).length, 2, `${path}: ${oldText}`);
        text = text.replace(oldText, () => newText);
      }
      await writeFile(join(folder, path), text);
    };
    await apply("tests/test_api.py");
    assert.match(run().stderr, /FAILED \(failures=1\)/);
    await apply("orders/api.py");
    assert.match(run().stderr, /Ran 1\d tests[^]*OK/);
  } finally {
    await rm(folder, { recursive: true, force: true });
  }
});

test("reconcile.py", () => { execFileSync("python3", [join(here, "test/reconcile_test.py")], { stdio: "pipe" }); });
