// A Pi extension: each file Pi's tools read or write becomes a line for `sweep -f` (acts.mojo). A file named in a shell command
// counts as written where it changed while the command ran, else as read. A line `sweep -a` writes is a question put to Pi;
// what Pi says then stands at the file it names.
import { appendFileSync, readFileSync, statSync } from "node:fs";
import { relative, resolve } from "node:path";

const record = process.env.SWEEP_ACTS ?? "/tmp/sweep.acts", who = process.env.SWEEP_NAME ?? "pi", asks = process.env.SWEEP_ASKS ?? "/tmp/sweep.ask";
const began = new Map();
const sizeOf = path => statSync(path, { throwIfNoEntry: false })?.size ?? 0;

export default function (pi) {
  const tell = (how, cwd, path, line = 0) => {
    const inside = relative(cwd, resolve(cwd, path)), file = statSync(resolve(cwd, path), { throwIfNoEntry: false });
    if (file?.isFile() && !inside.startsWith("..") && !/\s/.test(inside)) {
      appendFileSync(record, `${who} ${how} ${inside} ${file.size} ${line}\n`);
      opened.push(inside);
    }
  };
  let listening, opened = [];
  pi.on("session_start", () => {
    let heard = sizeOf(asks);
    clearInterval(listening);
    listening = setInterval(() => {
      if (sizeOf(asks) <= heard) return;
      const text = readFileSync(asks).subarray(heard), whole = text.lastIndexOf(10) + 1;
      heard += whole;
      for (const question of text.subarray(0, whole).toString().split("\n").filter(Boolean)) pi.sendUserMessage(question, { deliverAs: "followUp" });
    }, 250);
  });
  const textOf = ({ content }) => typeof content === "string" ? content : content.filter(part => part.type === "text").map(part => part.text).join(" ");
  pi.on("message_start", ({ message }) => {
    const path = message.role === "user" && textOf(message).match(/^(?:Explain|Who changed) the file ([^\s:]+)/)?.[1];
    if (path) opened = [path], appendFileSync(record, `${who} q ${path}\n`);
  });
  pi.on("message_end", ({ message }) => {
    const text = message.role === "assistant" ? textOf(message).replace(/\s+/g, " ").trim() : "";
    const about = opened.findLast(path => text.includes(path)) ?? opened.find(path => text.includes(path.split("/").at(-1))) ?? opened.at(-1);
    if (text && about) appendFileSync(record, `${who} t ${about} ${text.slice(0, 400)}\n`);
  });
  pi.on("session_shutdown", () => clearInterval(listening));
  pi.on("tool_call", ({ toolCallId }) => { began.set(toolCallId, Date.now()); });
  pi.on("tool_result", ({ toolCallId, toolName, input }, { cwd }) => {
    const start = began.get(toolCallId);
    began.delete(toolCallId);
    if (toolName !== "bash") {
      if (input.path) tell(toolName === "edit" || toolName === "write" ? "w" : "r", cwd, input.path, input.offset);
      return;
    }
    for (const word of new Set(input.command.match(/[\w.@+/-]+/g))) {
      const file = statSync(resolve(cwd, word), { throwIfNoEntry: false });
      if (file?.isFile()) tell(file.mtimeMs >= start ? "w" : "r", cwd, word);
    }
  });
}
