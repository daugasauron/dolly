// The recipe dolly-build init writes: it admits no request; a provider's rows are rows of a recipe. The README's
// example is one: its HTTP rows admit what its skill asks.
import assert from "node:assert/strict";
import { EventEmitter } from "node:events";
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

test("the README's example admits its API", async () => {
  const readme = await readFile(new URL("../README.md", import.meta.url), "utf8");
  const block = name => new RegExp(`^\`\`\`\\w+ ?${name}\\n([^]*?)^\`\`\`$`, "m").exec(readme)[1];
  const { httpPolicy } = inspectDollyfile(written(/^```Dollyfile\n([^]*?)^```$/m.exec(readme)[1]));
  const [asked] = /https:[^\s`|]+/.exec(block("public/skills/kestrel-api/SKILL.md"));
  assert(httpPolicy.rules.some(({ origin, pathPrefix }) => pathPrefix && asked.startsWith(origin + pathPrefix)));
});

// Pi 0.87.1 as far as lines go: before it is ready Enter sends nothing, one from before it took the terminal over comes as
// "\n", and a "!" command that starts beside another one takes the place its output is shown in.
test("lines sent while Pi starts are run in their order, each once, and every answer is shown", async context => {
  const own = Object.getOwnPropertyDescriptor(process, "stdin");
  context.after(() => Object.defineProperty(process, "stdin", own));
  const { default: extension } = await import("../scripts/dolly-build-init/public/agent/extensions/sandbox.js");
  for (const [enter, lines] of [["\n", ["! a", "! b"]], ["\r", ["! a", "! b"]], ["\r", ["! a", "! b", "! c"]],
    ["\r", ["! slow", "! b", "say it"]], ["\r", ["say it", "! a"]], ["\r", ["say it", "say more"]]]) {
    const stdin = Object.assign(new EventEmitter(), { isTTY: true }), entries = [], shown = [];
    Object.defineProperty(process, "stdin", { value: stdin, configurable: true });
    let ready = false, text = "", running = 0, start;
    stdin.on("data", key => {
      if (key !== "\r") return void (text += key);
      if (!ready) return;
      const line = text;
      text = "";
      if (!line.startsWith("!")) return void setTimeout(() => entries.push({ message: { role: "user" }, line }), 5);
      const alone = !running++;
      setTimeout(() => { running--; entries.push({ message: { role: "bashExecution" }, line }); if (alone) shown.push(line); }, line === "! slow" ? 200 : 10);
    });
    extension({ on: (_, handler) => { start = handler; }, registerCommand() {} });
    for (const line of lines) for (const key of [...line, enter]) stdin.emit("data", key);
    ready = true;
    start({}, { mode: "print", sessionManager: { getEntries: () => entries }, ui: { getEditorText: () => text } });
    for (const end = Date.now() + 3000; entries.length < lines.length && Date.now() < end;) await new Promise(later => setTimeout(later, 20));
    assert.deepEqual(entries.map(({ line }) => line), lines);
    assert.deepEqual(shown, lines.filter(line => line.startsWith("!")));
  }
});
