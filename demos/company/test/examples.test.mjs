// The examples as they are written: each recipe parses, its rows admit what its gateway lists and the
// gateway lists only services the rows reach; support and people can read and not write; finance's
// reconcile.py pairs what it should (reconcile_test.py).
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtemp, mkdir, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { DollyHttpPolicy } from "../../../page/http-policy.mjs";
import { inspectDollyfile } from "../../../site/dollyfile-view.mjs";
import { company } from "./company.mjs";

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
      policy.authorize(new URL(`http://127.0.0.1:9120${at}${path}`), pattern.split(" ")[0], new Headers(), 0);
    }
    for (const { origin, path = "", pathPrefix = path } of recipe.httpPolicy.rules) {
      assert.equal(origin, "http://127.0.0.1:9120");
      assert.ok(services.some(({ at }) => pathPrefix.startsWith(at)), pathPrefix);
    }
  });
}

test("support and people read the pages and tickets of theirs, and can write nothing", async () => {
  for (const [example, reads, refused] of [
    ["support", { "/jira/rest/api/2/issue/SUP-311": /Charged twice/, "/confluence/wiki/api/v2/pages/5001?body-format=storage": /reserves the amount/ },
      ["POST /jira/rest/api/2/issue/SUP-311/comment", "GET /jira/rest/api/2/issue/HR-1", "GET /github/repos/acme/web-shop"]],
    ["people", { "/confluence/wiki/api/v2/pages/6001?body-format=storage": /24 weeks/ },
      ["GET /jira/rest/api/2/issue/SUP-311", "POST /confluence/wiki/api/v2/pages"]]]) {
    const folder = await mkdtemp(join(tmpdir(), "dolly-company-"));
    await mkdir(join(folder, "site"));
    await writeFile(join(folder, "site/index.html"), "");
    const running = await company({ example, folder, site: join(folder, "site") });
    try {
      const ask = (path, method = "GET") => fetch(`${running.gateway}${path}`, { method, headers: { "sec-fetch-site": "same-origin" } });
      for (const [path, says] of Object.entries(reads)) assert.match(await (await ask(path)).text(), says);
      for (const [method, path] of refused.map(line => line.split(" "))) assert.ok([403, 404].includes((await ask(path, method)).status), `${method} ${path}`);
    } finally {
      running.close();
      await rm(folder, { recursive: true, force: true });
    }
  }
});

test("reconcile.py", () => { execFileSync("python3", [join(here, "test/reconcile_test.py")], { stdio: "pipe" }); });
