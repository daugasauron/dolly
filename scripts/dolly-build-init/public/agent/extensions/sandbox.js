// The sandbox's own words in Pi (Pi's docs/extensions.md): its name and the sentence a person sees first, and
// /network, which lists the requests the page lets this sandbox make. And no line is lost that somebody sends
// while Pi starts. settings.json, beside extensions/, keeps Pi's own start text away (quietStartup).
import { readFileSync } from "node:fs";

const start = "Ask for something, such as: what can you do here?";
const rows = () => readFileSync("/etc/dolly/Dollyfile", "utf8").split("\n").filter(line => line.startsWith("HTTP "));

// Until Pi is ready it answers Enter with "Startup is still in progress": from the first Enter on, keys wait here
// instead, and Ctrl+C drops them. The terminal's replies, which Pi asks for as it starts, go through.
const eachKey = /\x1b\[200~[^]*?\x1b\[201~|\x1b[\]P_][^]*?(?:\x07|\x1b\\)|\x1b\[[0-?]*[ -/]*[@-~]|\x1b?[^]/gu;
const isReply = key => /^\x1b(?:[\]P_]|\[(?:\?|.*t$))/.test(key), isCtrlC = key => /^(?:\x03|\x1b\[99;5u)$/.test(key);
function holdLines({ stdin } = process) {
  if (!stdin.isTTY) return () => {};
  const emit = stdin.emit, waiting = [];
  stdin.emit = (event, data) => {
    if (event !== "data") return emit.call(stdin, event, data);
    for (const key of String(data).match(eachKey) ?? []) {
      if (isCtrlC(key)) waiting.length = 0;
      if (key === "\r" || waiting.length && !isReply(key) && !isCtrlC(key)) waiting.push(key);
      else emit.call(stdin, event, key);
    }
    return true;
  };
  return () => {
    stdin.emit = emit;
    for (const key of waiting.splice(0)) stdin.emit("data", key);
  };
}

export default function (pi) {
  const giveLines = holdLines();
  pi.on("session_start", (_, ctx) => {
    setTimeout(giveLines);
    if (ctx.mode !== "tui") return;
    ctx.ui.setHeader((_, theme) => ({ render: width => [theme.bold(theme.fg("accent", "__NAME__".slice(0, width)))], invalidate() {} }));
    // A notice replaces the one before it, here the image's.
    ctx.ui.notify(ctx.modelRegistry.getAvailable().length ? start
      : rows().length ? "No API key yet. Type /login, choose the provider, paste a key (it shows as you type); then ask for something."
        : "No model yet. In the project: npx dolly-build add __NAME__ --model anthropic, then reload when npm start says so.", "info");
  });
  pi.registerCommand("network", {
    description: "List the requests the page lets this sandbox make",
    handler: async (_, ctx) => ctx.ui.notify(rows().join("\n") || "None: the recipe has no HTTP row", "info"),
  });
}
