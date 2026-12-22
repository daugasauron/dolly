// A demo test that asks for a GPU window (demoTest's `webgpu: "window"`) runs in the round's GPU stage, on a
// display: run-browser-tests.mjs's `display` list says which. One missing from it runs in the
// suites stage, which gives no display, and fails at its browser's launch.
import assert from "node:assert/strict";
import { readFile, readdir } from "node:fs/promises";
import test from "node:test";

const demos = new URL("./", import.meta.url);

test("every demo test that asks for a GPU window is in run-browser-tests.mjs's display list", async () => {
  const runner = await readFile(new URL("run-browser-tests.mjs", demos), "utf8");
  const listed = new Set([...runner.slice(runner.indexOf("const display = new Map(")).matchAll(/\["([a-z0-9-]+\/test\/[a-z0-9-]+\.mjs)",/g)]
    .map(([, path]) => path));
  const asking = [];
  for (const demo of await readdir(demos, { withFileTypes: true })) {
    if (!demo.isDirectory()) continue;
    const files = await readdir(new URL(`${demo.name}/test/`, demos)).catch(() => []);
    for (const file of files.filter(name => name.endsWith("-browser.mjs"))) {
      if (/\bwebgpu: (?!true)/.test(await readFile(new URL(`${demo.name}/test/${file}`, demos), "utf8"))) asking.push(`${demo.name}/test/${file}`);
    }
  }
  assert.ok(asking.length > 0);
  assert.deepEqual(asking.filter(path => !listed.has(path)), []);
});
