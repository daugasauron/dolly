// The recipe dolly-build init writes: it admits no request; a provider's rows are rows of a recipe. The README's
// example is one: its HTTP rows admit what its models.json and its skill ask.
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

test("the README's example admits its own model and API", async () => {
  const readme = await readFile(new URL("../README.md", import.meta.url), "utf8");
  const block = name => new RegExp(`^\`\`\`\\w+ ?${name}\\n([^]*?)^\`\`\`$`, "m").exec(readme)[1];
  const { httpPolicy } = inspectDollyfile(written(/^```Dollyfile\n([^]*?)^```$/m.exec(readme)[1]));
  const { company } = JSON.parse(block("public/agent/models.json")).providers;
  assert(httpPolicy.rules.some(({ origin, path }) => `${origin}${path}` === `${company.baseUrl}/chat/completions`));
  const [asked] = /https:[^\s`|]+/.exec(block("public/skills/kestrel-api/SKILL.md"));
  assert(httpPolicy.rules.some(({ origin, pathPrefix }) => pathPrefix && asked.startsWith(origin + pathPrefix)));
});
