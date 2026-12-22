// The recipe dolly-build init writes: its commented rows for a model of the project's own, uncommented
// as they say, are rows of the recipe and a models.json whose address the HTTP row admits.
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { test } from "node:test";
import { inspectDollyfile } from "../site/dollyfile-view.mjs";

test("init's recipe names a model of the project's own once its comment is taken off", async () => {
  const template = await readFile(new URL("../scripts/dolly-build-init/Dollyfile", import.meta.url), "utf8");
  const head = "DOLLY 8\nAPPLICATION own-model\nREQUIRES HOST http@0\nREQUIRES HOST runtime@0\n";
  const recipe = head + template.replace("__INSTALL__\n", "")
    .replace(/^# (?=HTTP POST https:\/\/llm\.example\.com|FILE \S+models\.json|    )/gm, "");
  const { httpPolicy, files } = inspectDollyfile(recipe);
  const { company } = JSON.parse(files.find(({ path }) => path === "/home/dolly/.pi/agent/models.json").body).providers;
  assert(httpPolicy.rules.some(({ origin, path }) => `${origin}${path}` === `${company.baseUrl}/chat/completions`));
});
