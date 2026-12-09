// SPDX-License-Identifier: MIT
// Pi on Dolly's desktop (the pi-desktop package): it sees the X server's screen and works it with
// the pointer and the keyboard, as a person does. x11-shot takes the screen as a PNG; xdotool
// moves, clicks, types and presses keys through the server's XTEST extension. Pi's shell tool can
// run xdotool itself too, for window searches and the like.
import { spawn } from "node:child_process";
import { readFile, rm } from "node:fs/promises";

// A command's standard output, or its error.
const run = (command, args) => new Promise((resolve, reject) => {
  const child = spawn(command, args, { stdio: ["ignore", "pipe", "pipe"] });
  let output = "", errors = "";
  child.stdout.on("data", bytes => { output += bytes; });
  child.stderr.on("data", bytes => { errors += bytes; });
  child.on("error", reject);
  child.on("close", status => status === 0 ? resolve(output.trim())
    : reject(new Error(`${command} ${args.join(" ")}: ${errors.trim() || `status ${status}`}`)));
});

// Keys and text go to the focused window, and Pi's own terminal (WINDOWID) takes Escape as abort:
// an Escape meant for dmenu stopped the Fable audit's Pi twice (9 December). They are refused there,
// all but IceWM's chords, which open programs wherever the focus is (ctrl+alt+w closes the focused one).
const managerChord = key => /^(ctrl|control)\+alt\+/i.test(key) && !/\+w$/i.test(key);
async function keyboardElsewhere(index, action) {
  if (action.type === "key" && String(action.keys ?? "").split(/\s+/).filter(Boolean).every(managerChord)) return;
  if (process.env.WINDOWID && await run("xdotool", ["getactivewindow"]) === process.env.WINDOWID) {
    throw new Error(`action ${index + 1}: the keyboard is on your own terminal, where Escape aborts you and text ` +
      "goes into your prompt; click the window the keys are for first");
  }
}

// The screen as a PNG, and its size, from the PNG's header.
async function screenshot() {
  const file = `/tmp/pi-desktop-${process.pid}.png`;
  await run("x11-shot", [file]);
  const png = await readFile(file);
  await rm(file, { force: true });
  return { size: `${png.readUInt32BE(16)}x${png.readUInt32BE(20)}`,
    image: { type: "image", mimeType: "image/png", data: png.toString("base64") } };
}

const buttons = { left: "1", middle: "2", right: "3" };
const at = ({ x, y }) => {
  if (!Number.isFinite(x) || !Number.isFinite(y)) throw new Error("an action's x and y are screen pixels");
  return [String(Math.round(x)), String(Math.round(y))];
};
// One action as the xdotool command lines that run it, in order. An app takes the keys that reach
// it in one frame together, and a key may move the keyboard elsewhere: GridCraft's Return closes Go
// To, and a value's first key starts the cell's edit, which drops the frame's other keys. On Dolly a
// frame can take over 100 ms (a value typed a key every 100 ms straight after Go To lost keys, 0.65
// became 65, round 10 of 0.1.10; at 15 ms a key 0.50 became 50). So text is typed a key every
// 100 ms, its first key alone, half a second after the action before and half a second before the rest.
export function commands(action) {
  const button = buttons[action.button ?? "left"];
  switch (action.type) {
    case "move": return [["mousemove", ...at(action)]];
    case "click": return [["mousemove", ...at(action), "click", "--repeat", String(action.count ?? 1), button]];
    case "drag": {
      const path = action.path ?? [];
      if (path.length < 2) throw new Error("a drag's path has two points or more");
      return [["mousemove", ...at(path[0]), "mousedown", button,
        ...path.slice(1).flatMap(point => ["sleep", "0.02", "mousemove", ...at(point)]), "sleep", "0.05", "mouseup", button]];
    }
    case "type": {
      // xdotool types a newline as nothing here (the audit's text reached Mousepad without its line
      // breaks): each one is a Return.
      const lines = (text, delay) => text.split("\n").flatMap((line, index) =>
        [...index ? [["sleep", "0.1"], ["key", "Return"]] : [], ...line ? [["type", ...delay, "--", line]] : []]);
      const [first, ...rest] = String(action.text ?? "");
      if (first === undefined) return [];
      return [["sleep", "0.5"], ...lines(first, []), ["sleep", "0.5"], ...lines(rest.join(""), ["--delay", "100"])];
    }
    case "key": return [["key", "--delay", "40", "--", ...String(action.keys ?? "").split(/\s+/).filter(Boolean)]];
    case "scroll": return [["mousemove", ...at(action), "click", "--repeat", String(action.amount ?? 3),
      action.direction === "up" ? "4" : action.direction === "left" ? "6" : action.direction === "right" ? "7" : "5"]];
    default: throw new Error(`no action ${action.type}`);
  }
}

const about = "Screenshots are the whole screen at its own size, given with each, top-left (0,0): their pixels " +
  "are the coordinates actions take. It is an X11 desktop under IceWM: a taskbar along the top, its windows' " +
  "buttons in it, and a title bar on each window. Keys: Ctrl+Alt+Return a terminal (Ghostty), Ctrl+Alt+B the " +
  "browser (Ladybird), Ctrl+Alt+P amy-gui, which installs applications by category, Ctrl+Alt+S the System " +
  "Monitor, Ctrl+Alt+R a launcher that starts an application by name, Ctrl+Alt+M the menu, Ctrl+Alt+F " +
  "maximizes a window, Ctrl+Alt+W closes it, Ctrl+Alt+N goes to the next. A terminal's `amy install NAME` " +
  "installs a package (`amy list` lists them). You run in a terminal window yourself: keep it open.";

// What the model is sent keeps only the newest screenshots: each request carries the whole
// conversation, and a screen is hundreds of KB. Older ones go forty at a time, so that most
// requests resend the same beginning, which providers cache. Each time they go, the provider
// caches the whole conversation again: about $2.50 at 200,000 tokens on Fable, when six at a time
// made that every sixth screenshot; a kept screenshot costs a cached read, under a hundredth of a cent.
export function recentScreens(messages, { batch = 40, kept = 4 } = {}) {
  const screens = messages.flatMap((message, index) => Array.isArray(message.content) &&
    message.content.some(part => part.type === "image") ? [index] : []);
  const shown = new Set(screens.slice(Math.max(0, Math.floor((screens.length - 1) / batch) * batch - kept)));
  return messages.map((message, index) => !Array.isArray(message.content) || shown.has(index) ? message
    : { ...message, content: message.content.map(part => part.type === "image" ? { type: "text", text: "[an earlier screenshot]" } : part) });
}

// The transcript shows a result's text, not its screenshot: a terminal keeps each image it shows,
// and Pi's Ghostty grew from 854 MB to 1.39 GB over the audit's forty screenshots.
const textOnly = (result, _options, theme) => ({
  render: width => [theme.fg("muted", (result.content ?? []).filter(part => part.type === "text")
    .map(part => part.text).join(" ").slice(0, width))],
  invalidate() {},
});

export default function desktopTools(pi) {
  pi.on("context", event => ({ messages: recentScreens(event.messages) }));
  pi.registerTool({
    name: "desktop_screenshot",
    label: "screenshot",
    executionMode: "sequential",
    renderResult: textOnly,
    description: `Look at the desktop: returns a screenshot of the whole screen. ${about}`,
    parameters: { type: "object", properties: {}, additionalProperties: false },
    async execute() {
      const { size, image } = await screenshot();
      return { content: [{ type: "text", text: `The screen now, ${size}.` }, image], details: {} };
    },
  });

  pi.registerTool({
    name: "desktop",
    label: "desktop",
    executionMode: "sequential",
    renderResult: textOnly,
    description: "Work the desktop with the pointer and the keyboard, as a person does: the actions run in order " +
      "through the X server, then a screenshot shows the result. move: x,y. click: x,y, button (left, middle, " +
      "right), count (2 for a double click). drag: a path of {x,y} points with a button held, for selecting, " +
      "moving windows by their title bars and drawing. type: text into the focused window. key: X key names " +
      "separated by spaces, modifiers joined by + (ctrl+s, ctrl+alt+Return, alt+F4, Return, Escape, Tab, " +
      "BackSpace, Up). scroll: x,y, direction (up, down, left, right), amount. wait: ms, for a program to " +
      `open or draw. Click a window before typing into it. ${about}`,
    parameters: {
      type: "object",
      properties: {
        actions: {
          type: "array",
          maxItems: 40,
          items: {
            type: "object",
            properties: {
              type: { type: "string", enum: ["move", "click", "drag", "type", "key", "scroll", "wait"] },
              x: { type: "number" }, y: { type: "number" },
              button: { type: "string", enum: ["left", "middle", "right"] },
              count: { type: "integer", minimum: 1, maximum: 3 },
              path: { type: "array", items: { type: "object", properties: { x: { type: "number" }, y: { type: "number" } },
                required: ["x", "y"] } },
              text: { type: "string" }, keys: { type: "string" },
              direction: { type: "string", enum: ["up", "down", "left", "right"] },
              amount: { type: "integer", minimum: 1, maximum: 30 },
              ms: { type: "integer", minimum: 0, maximum: 10000 },
            },
            required: ["type"],
          },
        },
      },
      required: ["actions"],
      additionalProperties: false,
    },
    async execute(_id, { actions }, signal) {
      for (const [index, action] of actions.entries()) {
        if (signal?.aborted) throw new Error("aborted");
        if (action.type === "key" || action.type === "type") await keyboardElsewhere(index, action);
        if (action.type === "wait") await new Promise(resolve => setTimeout(resolve, action.ms ?? 500));
        else for (const args of commands(action)) await run("xdotool", args);
      }
      // What the actions set going draws before the screenshot.
      await new Promise(resolve => setTimeout(resolve, 600));
      const { size, image } = await screenshot();
      return { content: [{ type: "text", text: `Did ${actions.length} action(s); the screen now, ${size}.` }, image],
        details: { actions } };
    },
  });
}
