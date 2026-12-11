// A Pi extension: Corp's interview. Pi opens it in a new session, and tells the hiring service
// ($INTERVIEW_EVENTS) what passes between the candidate and itself, one event after another, in
// order: each message the candidate sends, each of Pi's with the interview_record calls it made,
// each tool Pi ran and the answers of each form. interview_record is how the interviewer marks
// the interview's progress; it draws nothing in the conversation.
const url = process.env.INTERVIEW_EVENTS;
let sent = Promise.resolve();
const post = event => {
  if (url) sent = sent.then(() => fetch(url, { method: "POST", headers: { "content-type": "application/json" },
    body: JSON.stringify(event) })).catch(() => {});
};
const nothing = { render: () => [], invalidate() {} };

export default function interview(pi) {
  // The opening is the extension's, so it is not reported as the candidate's.
  pi.on("session_start", (event, ctx) => {
    if (event.reason === "startup" && !ctx.sessionManager.getEntries().some(entry => entry.type === "message")) {
      pi.sendUserMessage("Begin the interview.");
    }
  });
  pi.on("input", event => {
    if (event.source !== "extension") post({ kind: "prompt", text: event.text });
  });
  pi.on("message_end", ({ message }) => {
    if (message.role !== "assistant") return;
    const parts = Array.isArray(message.content) ? message.content : [];
    const text = parts.filter(part => part.type === "text").map(part => part.text).join("").trim();
    const records = parts.filter(part => part.type === "toolCall" && part.name === "interview_record").map(part => part.arguments);
    if (text || records.length) post({ kind: "reply", text, records });
  });
  pi.on("tool_result", ({ toolName, input, isError, details }) => {
    if (toolName === "interview_record") return;
    if (toolName === "ask_user") return post({ kind: "form", answers: details?.answers ?? [] });
    post({ kind: "tool", tool: toolName, target: String(input?.command ?? input?.path ?? ""), error: isError });
  });

  pi.registerTool({
    name: "interview_record",
    label: "interview record",
    exposure: "model-only",
    description:
      "Record the interview's progress for Corp's report. It shows nothing in the conversation. Call it when you " +
      "ask a chain's opening question (step ask), with each follow-up on a vague, wrong or missing answer " +
      "(follow-up), with each question a link deeper after a good answer (deeper), and as you leave a chain " +
      "(done), with the points the candidate covered and missed and a one-line note on depth and reasoning. " +
      "The chains are setup, the ids of the interview skill's questions, and practical.",
    parameters: {
      type: "object",
      properties: {
        chain: { type: "string", description: "setup, practical, or a question's id" },
        step: { type: "string", enum: ["ask", "follow-up", "deeper", "done"] },
        covered: { type: "array", items: { type: "string" }, description: "done: the points the candidate made" },
        missed: { type: "array", items: { type: "string" }, description: "done: the points they did not" },
        note: { type: "string", description: "done: one line on depth and reasoning, for a senior's bar" },
      },
      required: ["chain", "step"],
      additionalProperties: false,
    },
    async execute() {
      return { content: [{ type: "text", text: "Recorded." }], details: {} };
    },
    renderShell: "self",
    renderCall: () => nothing,
    renderResult: () => nothing,
  });
}
