// Pi's tools for 3D New Era AI's editor: the editor's own MCP tools, called through `newera mcp`,
// which attaches to the open window (its socket on Dolly), so each change is the window's, in its
// one undo history. This is a Pi extension: Pi has no MCP client of its own.
import { spawn } from "node:child_process";

// One `newera mcp` for the session, spoken to in JSON-RPC lines on its stdin and stdout.
function connect() {
  const server = spawn("newera", ["mcp"], { stdio: ["pipe", "pipe", "pipe"] });
  const waiting = new Map();
  let next = 1, buffered = "", said = "";
  server.stdout.setEncoding("utf8");
  server.stderr.setEncoding("utf8");
  server.stderr.on("data", (text) => { said = (said + text).slice(-2000); });
  server.stdout.on("data", (text) => {
    buffered += text;
    for (let end; (end = buffered.indexOf("\n")) >= 0;) {
      const line = buffered.slice(0, end).trim();
      buffered = buffered.slice(end + 1);
      if (!line) continue;
      const message = JSON.parse(line);
      const answer = waiting.get(message.id);
      if (!answer) continue;
      waiting.delete(message.id);
      if (message.error) answer.reject(new Error(message.error.message));
      else answer.resolve(message.result);
    }
  });
  const ended = () => {
    for (const answer of waiting.values()) answer.reject(new Error(`newera mcp ended: ${said.trim()}`));
    waiting.clear();
  };
  server.on("close", ended);
  server.on("error", ended);
  const send = (message) => server.stdin.write(`${JSON.stringify({ jsonrpc: "2.0", ...message })}\n`);
  return {
    request: (method, params) => new Promise((resolve, reject) => {
      const id = next++;
      waiting.set(id, { resolve, reject });
      send({ id, method, params });
    }),
    notify: (method, params) => send({ method, params }),
  };
}

export default async function newera(pi) {
  const editor = connect();
  const hello = await editor.request("initialize", {
    protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "Pi", version: "1" },
  });
  editor.notify("notifications/initialized", {});
  const { tools } = await editor.request("tools/list", {});
  for (const tool of tools) {
    pi.registerTool({
      name: tool.name,
      label: `editor: ${tool.name}`,
      description: tool.description ?? tool.name,
      parameters: tool.inputSchema,
      async execute(_id, parameters) {
        const result = await editor.request("tools/call", { name: tool.name, arguments: parameters ?? {} });
        const content = (result.content ?? []).map((item) => item.type === "image"
          ? { type: "image", data: item.data, mimeType: item.mimeType }
          : { type: "text", text: item.text ?? JSON.stringify(item) });
        if (result.isError) throw new Error(content.map((item) => item.text ?? "").join("\n"));
        return { content, details: {} };
      },
    });
  }
  // A first read, so the editor's Connect your AI dialog shows Pi as connected.
  await editor.request("tools/call", { name: "home", arguments: { detail: "summary" } });
  // The server's own guide to its tools, for every turn.
  pi.on("before_agent_start", (event) => ({ systemPrompt: `${event.systemPrompt}\n\n# 3D New Era AI\n\n${hello.instructions ?? ""}` }));
}
