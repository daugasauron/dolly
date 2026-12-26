import assert from "node:assert/strict";
import { existsSync, readdirSync, readFileSync } from "node:fs";
import test from "node:test";

const demo = new URL("../", import.meta.url);
const read = name => readFileSync(new URL(name, demo), "utf8");

test("every model description is installed by the packages it names, or downloaded from its source", () => {
  const provider = read("Dollyfile-pi-llm");
  for (const name of readdirSync(new URL("models/", demo))) {
    const id = name.slice(0, -5), model = JSON.parse(read(`models/${name}`));
    assert.ok(existsSync(new URL(`licenses/${model.source.license}`, demo)), `${id}: no license ${model.source.license}`);
    if (model.packages) {
      const recipes = model.packages.map(image => read(`Dollyfile-${image}`)).join("\n");
      for (const file of [...Object.keys(model.files), name]) {
        assert.match(recipes, new RegExp(` /usr/share/dolly/llm/${file.replaceAll(".", "\\.")}$`, "m"), `${id}: no recipe writes ${file}`);
      }
      assert.match(recipes, new RegExp(`^FILE /usr/share/dolly/llm/${name.replaceAll(".", "\\.")}$`, "m"), `${id}: its description is not retained`);
    } else {
      // /local downloads the one file from its pinned source and keeps it only at this digest.
      assert.equal(Object.keys(model.files).length, 1, `${id}: a model without a package is one file`);
      assert.match(model.source.sha256, /^[0-9a-f]{64}$/, `${id}: no SHA-256 to check the download against`);
    }
    // /local lists every model by the description pi-llm holds, before it is installed.
    assert.ok(provider.split("\n").includes(`FILE /usr/share/dolly/llm/${name}`), `${id}: pi-llm does not list it`);
    assert.ok(model.gpu.f16 > 0 && model.gpu.f32 > 0, `${id}: /local shows the GPU memory measured with each shader kind`);
    assert.ok(model.pi.contextWindow >= 16384, `${id}: Pi's prompt and compaction settings need 16,384 tokens of context`);
  }
});

test("/local's choices name models there are, and the default context was measured for each it offers first", () => {
  const choices = JSON.parse(read("choices.json"));
  const ids = readdirSync(new URL("models/", demo)).map(name => name.slice(0, -5));
  assert.deepEqual(Object.keys(choices.words).sort(), ids.sort(), "a word on each model, and on no other");
  assert.ok(choices.first.includes(choices.recommended));
  for (const id of choices.first) {
    for (const shaders of ["f16", "f32"]) assert.ok(choices.memory[id]?.[shaders]?.[choices.context] > 0, `${id}: no memory measured at ${choices.context} tokens with ${shaders}`);
  }
  for (const [id, kinds] of Object.entries(choices.memory)) for (const sizes of Object.values(kinds)) {
    assert.ok(ids.includes(id) && Object.keys(sizes).every(size => choices.contexts.includes(Number(size))), `${id}: a size /local does not offer`);
  }
});
