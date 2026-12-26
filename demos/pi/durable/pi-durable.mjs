// pi-durable: one durable agent for each folder, on pi-durable's Harness with Pi's models, accounts and default model.
// Everything it does is on disk before it shows, so an agent whose process ended goes on where it was.
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { BACKGROUND_CONTEXT as context } from "@earendil-works/chord/context";
import { createRegistry, Harness } from "@earendil-works/pi-durable";
import { NodeExecutionEnv } from "@earendil-works/pi-durable/env/node";
import { openNodeJsonlStorage } from "@earendil-works/pi-durable/storage/jsonl/node";
import { CodingTools } from "@earendil-works/pi-durable/tools";
import { ModelRuntime, SettingsManager } from "@earendil-works/pi-coding-agent";

const fail = message => { console.error(`pi-durable: ${message}`); process.exit(1); };
const cwd = process.cwd(), request = process.argv.slice(2).join(" ").trim();
const agentFolder = process.env.PI_CODING_AGENT_DIR ?? join(homedir(), ".pi/agent");
const folder = join(agentFolder, "durable", encodeURIComponent(cwd));
// In /run, which a saved session leaves out as it does the process.
const owner = `/run/pi-durable-${encodeURIComponent(cwd)}`;

// The storage takes one writer and has no lock of its own. After a crash the number may be another program's.
function writer() {
  try {
    const pid = readFileSync(owner, "utf8");
    return readFileSync("/proc/processes", "utf8").split("\n").some(line => line.startsWith(`${pid} `) && line.includes("/pi-durable.mjs")) && pid;
  } catch { return undefined; }
}
const other = writer();
if (other) fail(`process ${other} runs this folder's agent`);
for (const path of [folder, "/run"]) mkdirSync(path, { recursive: true });
writeFileSync(owner, `${process.pid}`);

const models = await ModelRuntime.create();
const settings = SettingsManager.create(cwd, agentFolder);
const model = models.getModel(settings.getDefaultProvider(), settings.getDefaultModel()) ?? (await models.getAvailable())[0];
if (!model) fail("no model: start pi and use /login, or set a provider's key");

const registry = createRegistry();
registry.install(CodingTools);
const harness = await Harness.open(await openNodeJsonlStorage(folder, context), {
  models, registry, env: () => new NodeExecutionEnv({ cwd }),
  onReport: report => console.error(`pi-durable: ${report.kind}: ${report.error?.message ?? report.reason ?? ""}`),
}, context);
const root = await harness.root(context, { agent: { model: { provider: model.provider, modelId: model.id }, cwd } });

const brief = value => { const text = String(value).trim(); return text.length > 400 ? `${text.slice(0, 400)} ...` : text; };
function show(message) {
  const parts = typeof message.content === "string" ? [{ type: "text", text: message.content }] : message.content;
  for (const part of parts) {
    if (part.type === "toolCall") console.log(`$ ${part.name} ${brief(JSON.stringify(part.arguments))}`);
    else if (part.type === "text" && part.text.trim()) console.log(message.role === "toolResult" ? brief(part.text) : `${message.role === "user" ? "> " : ""}${part.text}`);
  }
  if (message.errorMessage) console.log(`(${message.errorMessage})`);
}

const left = (await harness.inspect(context)).tasks.length;
if (!request && !left) fail("nothing was left undone here; pi-durable REQUEST gives it work");
if (left) console.log("(going on with what was left)");
const watch = await root.watch(context);
const seen = new Set(watch.value.entries.map(entry => entry.id));
watch.start(async call => {
  if (call.kind !== "value") return;
  for (const entry of call.value.entries) if (!seen.has(entry.id)) { seen.add(entry.id); for (const message of entry.model ?? []) show(message); }
});
harness.resume();
if (request) await root.submit({ type: "input", content: request }, context);
await root.waitForIdle(context);
await watch.stop();
await harness.close(context);
await models.settleCredentialWrites();
process.exit(0);
