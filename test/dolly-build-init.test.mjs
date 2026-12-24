// The recipe dolly-build init writes: it admits no request; a provider's rows are rows of a recipe; its commented rows for a model of the project's own, uncommented
// as they say, are rows of the recipe and a models.json whose address the HTTP row admits.
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { test } from "node:test";
import { inspectDollyfile } from "../site/dollyfile-view.mjs";

const template = await readFile(new URL("../scripts/dolly-build-init/Dollyfile", import.meta.url), "utf8");
const written = models => "DOLLY 8\nAPPLICATION own-model\nREQUIRES HOST http@0\nREQUIRES HOST runtime@0\n" +
  template.replace("__MODELS__", models).replace("__INSTALL__\n", "");

test("init's recipe admits no request until a provider is named, and then its own alone", async () => {
  assert.equal(inspectDollyfile(written("")).httpPolicy, null);
  const providers = await readFile(new URL("../scripts/dolly-build-init/providers.txt", import.meta.url), "utf8");
  for (const line of providers.trim().split("\n")) {
    const { httpPolicy: { rules } } = inspectDollyfile(written(`${line.slice(line.indexOf(" ") + 1)}\n`));
    assert.equal(rules.length, 1, line);
    assert.deepEqual(rules[0].methods, ["POST"], line);
  }
});

test("init's recipe names a model of the project's own once its comment is taken off", async () => {
  const recipe = written("").replace(/^# (?=HTTP POST https:\/\/llm\.example\.com|FILE \S+models\.json|    )/gm, "");
  const { httpPolicy, files } = inspectDollyfile(recipe);
  const { company } = JSON.parse(files.find(({ path }) => path === "/home/dolly/.pi/agent/models.json").body).providers;
  assert(httpPolicy.rules.some(({ origin, path }) => `${origin}${path}` === `${company.baseUrl}/chat/completions`));
});
