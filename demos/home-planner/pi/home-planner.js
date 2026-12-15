// This is a Pi extension of the home planner's. What the person types to Pi goes with a picture
// of the plan and the 3D view as they see them, their pen marks on them in their colours, and
// with what the app says of them (the plan's file, what is selected, the marks): the app makes
// both when asked, as for `plan shot`. "undo" alone undoes the plan's last change, as Ctrl+Z
// does in the app, for a screen without keys.
import { existsSync, mkdirSync, readFileSync, renameSync, writeFileSync } from "node:fs";

const directory = "/tmp/home-planner";
const sleep = milliseconds => new Promise(resolve => setTimeout(resolve, milliseconds));

// The app's picture and its words, or null when the app does not answer.
async function picture() {
  mkdirSync(`${directory}/shots`, { recursive: true });
  const id = `${Date.now()}-${process.pid}`;
  const path = `${directory}/shots/said-${id}.png`;
  writeFileSync(`${directory}/shot.request.part`, `${id} ${path}\n`);
  renameSync(`${directory}/shot.request.part`, `${directory}/shot.request`);
  for (let waited = 0; waited < 10000; waited += 100) {
    if (existsSync(path)) {
      const context = existsSync(`${path}.txt`) ? readFileSync(`${path}.txt`, "utf8") : "";
      return { data: readFileSync(path).toString("base64"), context };
    }
    await sleep(100);
  }
  return null;
}

export default function homePlanner(pi) {
  pi.on("input", async (event) => {
    if (event.source !== "interactive" || event.text.startsWith("/")) return { action: "continue" };
    if (event.text.trim().toLowerCase() === "undo") {
      writeFileSync(`${directory}/undo.request`, "");
      return { action: "handled" };
    }
    const shot = await picture();
    if (!shot) return { action: "continue" };
    return {
      action: "transform",
      text: shot.context ? `${event.text}\n\n(${shot.context})` : event.text,
      images: [...(event.images ?? []), { type: "image", data: shot.data, mimeType: "image/png" }],
    };
  });
}
