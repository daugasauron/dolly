// The package npm in a default session: a repository's scripts run with the names they call, node,
// npm and npx; its packages come from a fixture registry in npm's place, and node --test reports them.
// Usage: [DOLLY_BROWSER=firefox] node demos/javascript/test/npm-browser.mjs
import assert from "node:assert/strict";
import { demoTest, redirectFetch } from "../../browser.mjs";
import { npmRegistry, registry } from "./fixtures/npm-registry.mjs";

const fixture = npmRegistry("/npm");
const project = {
  "package.json": JSON.stringify({ name: "orders", version: "1.2.0", dependencies: { "dolly-hello": "~1.1.0" }, scripts: {
    pretest: "echo BEFORE-$npm_package_name", test: "node --test", posttest: "echo AFTER-$npm_lifecycle_event",
    hello: "dolly-hello", words: "NODE_ENV=test node words.js", broken: "exit 4" } }, null, 2),
  "words.js": "console.log(`WORDS-${process.env.NODE_ENV}-${process.argv.slice(2).join('|')}`);\n",
  "src/sum.mjs": "export const sum = (...values) => values.reduce((total, value) => total + value, 0);\n",
  "test/sum.test.mjs": `import assert from "node:assert/strict";
import { after, before, describe, it, mock, test } from "node:test";
import { sum } from "../src/sum.mjs";
test("adds", () => assert.equal(sum(1, 2), 3));
describe("a suite", () => {
  let ready = false;
  before(() => { ready = true; });
  it("runs its hooks", () => assert.ok(ready));
  it("waits", async t => { await t.test("inside", () => new Promise(resolve => setTimeout(resolve, 5))); });
  it.skip("skips", () => assert.fail());
});
test("mocks", t => {
  const twice = t.mock.fn(value => value * 2);
  assert.deepEqual([1, 2].map(value => twice(value)), [2, 4]);
  assert.equal(twice.mock.callCount(), 2);
  mock.timers.enable({ apis: ["setTimeout"] });
  const late = mock.fn();
  setTimeout(late, 1000);
  mock.timers.tick(1000);
  mock.timers.reset();
  assert.equal(late.mock.callCount(), 1);
});
`,
  "test/config.test.js": `const assert = require("node:assert");
require("node:test")("CommonJS", () => assert.deepStrictEqual(require("../package.json").name, "orders"));
`,
};
// Not in the project at first.
const wrong = 'require("node:test")("is wrong", () => require("node:assert").deepStrictEqual({ total: [1, 2] }, { total: [1, 3] }));\n';

const files = { ...project, "wrong.test.js": wrong };
async function handle(request, response, path, headers) {
  if (!path.startsWith("/project/")) return fixture.handle(request, response, path, headers);
  response.writeHead(200, { ...headers, "content-type": "text/plain" }).end(files[path.slice("/project/".length)]);
  return true;
}
let report = "";
await demoTest("npm", { image: "default", timeout: 300_000, browser: process.env.DOLLY_BROWSER, server: { handle: (request, response, path, headers) => {
  if (path !== "/report") return handle(request, response, path, headers);
  report = "";
  request.setEncoding("utf8").on("data", chunk => { report += chunk; }).on("end", () => response.writeHead(204, headers).end());
  return true;
} } }, async ({ server, open }) => {
  const { run, text } = await open({ policy: { rules: [{ origin: registry, pathPrefix: "/", methods: ["GET"] },
    { origin: server.origin, pathPrefix: "/", methods: ["GET", "POST"] }] }, setup: redirectFetch(registry, `${server.origin}/npm`) });
  // All that a command prints, more than the screen shows, and its status.
  const output = async (command, status = 0) => {
    await run(`${command} > /tmp/report 2>&1`, status).catch(async error => { await run("cat /tmp/report"); throw new Error(`${error.message}\n${await text()}`); });
    await run(`curl -fsS --data-binary @/tmp/report ${server.origin}/report`);
    return report;
  };
  await run("amy install npm curl && man npm > /dev/null && mkdir -p /tmp/orders/src /tmp/orders/test && cd /tmp/orders");
  await run(Object.keys(project).map(name => `curl -fsS ${server.origin}/project/${name} -o ${name}`).join(" && "));
  assert.match(await output("(node --version && npm --version)"), /v22\.19\.0-janis\n10\.0\.0\+dolly/);

  await run("npm install && npm ls");
  assert.match(await output("npm run hello"), /> dolly-hello\n\nhello 1\.1\.0 left shared 1\.0\.0 shared 2\.0\.0/);
  assert.match(await output("(cd src && npm run words -- a 'b c')"), /WORDS-test-a\|b c/);
  await output("npm run broken", 4);
  await output("npm run absent", 1);
  await run("npm run --if-present absent");

  const passed = await output("npm test");
  for (const line of [/BEFORE-orders/, /✔ adds/, /▶ a suite/, /✔ runs its hooks/, /✔ inside/, /﹣ skips/, /✔ mocks/, /✔ CommonJS/, /tests 7/, /suites 1/, /pass 6/, /fail 0/, /skipped 1/, /AFTER-posttest/])
    assert.match(passed, line);
  await run(`curl -fsS ${server.origin}/project/wrong.test.js -o test/wrong.test.js`);
  const failed = await output("npm test", 1);
  for (const line of [/✖ is wrong/, /fail 1/, /\+ +2/, /- +3/, /wrong\.test\.js:1/]) assert.match(failed, line);
  assert.doesNotMatch(failed, /AFTER-/);
  assert.match(await output("node --test --test-name-pattern=adds test/sum.test.mjs"), /tests 1\n/);

  // A package added to package.json, and one fetched for its command alone.
  assert.match(await output("(npm install -D @dolly/shared@^1.0.0 && cat package.json)"), /"devDependencies": \{\n +"@dolly\/shared": "\^1\.0\.0"/);
  assert.equal(await output("npx -y dolly-command with words"), "command with words\n");
  await run("rm -r node_modules test && npm install && test -d node_modules/@dolly/shared");
  await output("npm publish", 1);
  await run("cd /workspace && rm -r /tmp/orders");
});
