// The sandbox's own words in Pi (Pi's docs/extensions.md): the sentence over the prompt until the
// first message, and /network, which lists the requests the page lets this sandbox make.
import { readFileSync } from "node:fs";

const start = "Ask for something, such as: what can you do here?";
const rows = () => readFileSync("/etc/dolly/Dollyfile", "utf8").split("\n").filter(line => line.startsWith("HTTP "));

export default function (pi) {
  pi.on("session_start", (_, ctx) => {
    if (ctx.mode !== "tui") return;
    ctx.ui.setWidget("start", [ctx.modelRegistry.getAvailable().length ? start
      : rows().length ? "No API key yet. Type /login, choose the provider, paste a key; then ask for something."
        : "No model yet. In the project: npx dolly-build add __NAME__ --model anthropic, then reload when npm start says so."]);
  });
  // A key given with /login takes effect with the next message, which the sentence has then led to.
  pi.on("agent_start", (_, ctx) => ctx.ui.setWidget("start", undefined));
  pi.registerCommand("network", {
    description: "List the requests the page lets this sandbox make",
    handler: async (_, ctx) => ctx.ui.notify(rows().join("\n") || "None: the recipe has no HTTP row", "info"),
  });
}
