// A Pi extension: the agent's hands on cher (demos/cher). It finds programs among the site's
// packages, installs them (amy), opens them in windows the person sees, and looks at, clicks and types
// in a window, all through the commands cherctl and amy. WORKSPACE_WINDOW is how the title of the
// agent's own window begins: a program opened "beside" shares the screen with it.
import { spawn } from "node:child_process";
import { readFile, rm } from "node:fs/promises";
import { basename, extname, resolve } from "node:path";

// The command's status and output; each line of its errors as it comes (amy's progress ends in \r).
function run(command, args, { signal, onLine } = {}) {
  return new Promise((settle, reject) => {
    if (signal?.aborted) return reject(new Error("aborted"));
    const child = spawn(command, args, { stdio: ["ignore", "pipe", "pipe"] });
    let output = "", errors = "";
    child.stdout.on("data", bytes => { output += bytes; });
    child.stderr.on("data", bytes => {
      errors += bytes;
      onLine?.(errors.split(/[\r\n]+/).filter(Boolean).at(-1) ?? "");
    });
    const kill = () => child.kill("SIGKILL");
    signal?.addEventListener("abort", kill);
    child.on("error", reject);
    child.on("close", status => {
      signal?.removeEventListener("abort", kill);
      if (signal?.aborted) reject(new Error("aborted"));
      else settle({ status, output, errors });
    });
  });
}
async function checked(command, args, options) {
  const result = await run(command, args, options);
  if (result.status !== 0) throw new Error(result.errors.trim() || `${command} ended with status ${result.status}`);
  return result.output;
}

// amy's categories ("Office", then "gridcraft | GridCraft" a line), by package.
export function readCategories(text) {
  const programs = new Map();
  let category = "";
  for (const line of text.split("\n").filter(Boolean)) {
    const [name, title] = line.split("|").map(part => part.trim());
    if (title === undefined) category = name;
    else programs.set(name, { title, category });
  }
  return programs;
}

// Packages whose name, title, category or description holds every word asked, those that open
// a window or the page first, then by where the words are.
export function matching(query, packages) {
  const words = query.toLowerCase().split(/\s+/).filter(Boolean);
  const score = ({ name, title = "", category = "", description, opens }) => {
    const near = `${name} ${title}`.toLowerCase(), all = `${near} ${category} ${description}`.toLowerCase();
    return words.every(word => all.includes(word)) ? 1 + (opens ? 4 : 0) + words.filter(word => near.includes(word)).length * 2 : 0;
  };
  return packages.map(item => [score(item), item]).filter(([points]) => points > 0)
    .sort(([left], [right]) => right - left).map(([, item]) => item);
}

async function catalog(signal) {
  const [list, apps, categories] = await Promise.all([
    checked("amy", ["list"], { signal }), checked("cherctl", ["apps"], { signal }),
    readFile("/usr/share/amy-categories/categories", "utf8").catch(() => ""),
  ]);
  const programs = readCategories(categories);
  const opens = new Map(apps.split("\n").filter(Boolean).map(line => line.split(" ")).map(([name, state, kind]) => [name, { state, kind }]));
  return list.split("\n").map(line => /^(\S+)\s+(?:(installed)|-)\s+(.*)$/.exec(line)).filter(Boolean).map(([, name, installed, description]) => {
    const app = opens.get(name);
    return { name, ...programs.get(name), description, installed: app ? app.state === "installed" : !!installed,
      megabytes: app && app.state !== "installed" ? Number(app.state) : undefined, opens: app?.kind };
  });
}

const text = (value, details = {}) => ({ content: [{ type: "text", text: value }], details });

// Installed with amy, its progress shown in the tool's row; the megabytes they take here, unpacked.
async function install(names, signal, update) {
  const sizes = new Map();
  await checked("amy", ["install", "--progress", ...names], { signal, onLine(line) {
    const [, name, came, size] = /fetching (\S+) from .*: ([\d.]+)\/([\d.]+) MB/.exec(line) ?? [];
    if (name) sizes.set(name, Number(size));
    update?.(text(name ? `Getting ${name}: ${came} of ${size} MB` : "Installing"));
  } });
  return [...sizes.values()].reduce((sum, size) => sum + size, 0);
}

// A program that draws with WebGPU ends at once where the browser has none; what shows its file then,
// to read and not to edit: a PDF its own command line makes, or the picture itself.
const withoutGpu = { gridcraft: "evince", wordcraft: "evince", deckcraft: "evince", photocraft: "gpicview" };

const windowLine = line => {
  const [id, workspace, flags, , , width, height, ...name] = line.split(" ");
  return { id, workspace: Number(workspace), focused: flags.split(",").includes("focused"),
    minimized: flags.split(",").includes("minimized"), width: Number(width), height: Number(height), name: name.join(" ") };
};
const windows = async signal => (await checked("cherctl", ["list"], { signal })).split("\n").filter(Boolean).map(windowLine);

export function oneColour(frame) {
  for (let at = 4; at < frame.length; at++) if (frame[at] !== frame[at - 4]) return false;
  return true;
}

async function picture(id, signal) {
  // A window is there before its program has drawn in it, and its first frames come one after another: the look is
  // at one that two reads give alike, or at the last where they never do (a film, a game).
  let empty = true, last;
  for (let tries = 0, drawn = 0; tries < 50 && drawn < 10; tries++) {
    if (tries) await pause(200);
    signal?.throwIfAborted();
    // A window that is gone, or whose pixels are on the GPU: cherctl says so.
    const frame = await readFile(`/dev/win/${id}/frame`).catch(() => undefined);
    empty = frame !== undefined && oneColour(frame);
    if (!frame || !empty && last?.equals(frame)) break;
    if (!empty) drawn++;
    last = frame;
  }
  const file = `/tmp/look-${process.pid}-${id}.png`;
  const [width, height] = (await checked("cherctl", ["look", id, file], { signal })).trim().split(" ");
  const data = (await readFile(file)).toString("base64");
  await rm(file, { force: true });
  const text = `Window ${id} now, ${width}x${height}.${empty ? " It is one colour all over: its program has drawn nothing yet." : ""}`;
  return { content: [{ type: "text", text }, { type: "image", mimeType: "image/png", data }], details: { id } };
}

const object = (properties, required) => ({ type: "object", properties, required, additionalProperties: false });
const id = { type: "string", description: "The window's id, as open_program or windows gave it" };
// Pi GPUI's row of a tool names it with this, or with the program's own `name`: "use window Mousepad".
const program = { type: "string", description: "The program's name, for the person who reads along" };
const pause = milliseconds => new Promise(settle => setTimeout(settle, milliseconds));

export default function programs(pi) {
  const tool = definition => pi.registerTool({ executionMode: "sequential", ...definition });

  tool({
    name: "find_program", label: "find a program",
    description: "Find programs and tools that can be installed here: applications with a window (spreadsheet, word " +
      "processor, browser, editors, image and PDF viewers), command-line tools and languages. Gives each one's name, " +
      "what it is, whether it is installed, whether it opens a window, and for those the megabytes to fetch.",
    parameters: object({ query: { type: "string", description: "One or two words: what it does, its name or a category " +
      "(Office, Internet, Tools, Programming, Media, System)" } }, ["query"]),
    async execute(_id, { query }, signal) {
      const found = matching(query, await catalog(signal)).slice(0, 12);
      if (!found.length) return text("Nothing matches. Try one plainer word, such as spreadsheet, browser, pdf or python.");
      return text(found.map(({ name, title, category, description, installed, megabytes, opens }) =>
        `${name}${title ? ` (${title}, ${category})` : ""}: ${description} [${installed ? "installed" : megabytes ? `${megabytes} MB to fetch` : "not installed"}` +
        `; ${opens === "window" ? "opens a window" : opens === "page" ? "takes the whole page until it is closed" : "a command or library, no window"}]`).join("\n"),
      { found: found.map(({ name }) => name) });
    },
  });

  tool({
    name: "install_program", label: "install",
    description: "Install packages by name (find_program gives the names). Their commands then work in the shell tool. " +
      "Tell the person first what you install and how large it is. open_program installs what it opens by itself.",
    parameters: object({ program: { type: "string", description: "Its name; several with a blank between" } }, ["program"]),
    async execute(_id, { program }, signal, update) {
      const names = program.split(/[\s,]+/).filter(Boolean);
      const megabytes = await install(names, signal, update);
      return text(`Installed ${names.join(", ")}${megabytes ? `, ${Math.ceil(megabytes)} MB here` : ""}.`, { names, megabytes });
    },
  });

  tool({
    name: "open_program", label: "open",
    description: "Open a program in a window for the person to see and use, with a file or a web address if given; it is " +
      "installed first where it is missing. beside: next to this conversation (the default); own: a tab of its own, " +
      "the whole screen. Returns the window's id. Open something when the person should see or use it, not for your own work.",
    parameters: object({
      name: { type: "string", description: "The program's name, as find_program gives it: gridcraft, wordcraft, ladybird, nvim, terminal..." },
      file: { type: "string", description: "A file's path, or an address (http://, https://, file://) for a browser" },
      place: { type: "string", enum: ["beside", "own"] },
    }, ["name"]),
    async execute(_id, { name, file, place = "beside" }, signal, update, context) {
      let megabytes = 0, note = "";
      const show = async (name, target) => {
        const needs = (await checked("cherctl", ["needs", name], { signal })).split(" ").map(word => word.trim()).filter(Boolean);
        if (needs.length) megabytes += await install(needs, signal, update);
        update?.(text(`Opening ${name}`));
        const beside = process.env.WORKSPACE_WINDOW;
        const opened = (await checked("cherctl", ["open", ...place === "beside" && beside ? ["--beside", beside] : [], name, ...target ? [target] : []], { signal })).trim();
        const [, id, blank] = /^(\d+) (has drawn nothing yet)$/.exec(opened) ?? [];
        if (blank) note = ` It ${blank}.`;
        return id ?? opened;
      };
      const target = file === undefined || file.includes("://") ? file : resolve(context.cwd, file);
      let window;
      try {
        window = await show(name, target);
      } catch (error) {
        const viewer = withoutGpu[name];
        if (!viewer || !/CreateSurface|adapter/i.test(error.message)) throw error;
        const why = `${name} draws with WebGPU, which this browser does not offer`;
        if (!target) throw new Error(`${why}: make the file with ${name}-cli and open that, a copy to read is shown then`);
        const copy = viewer === "evince" ? `/tmp/${basename(target, extname(target))}.pdf` : target;
        if (copy !== target) await checked(`${name}-cli`, ["convert", target, copy], { signal });
        window = await show(viewer, copy);
        return text(`${why}. A copy to read is open instead in ${viewer}, window ${window}; it cannot be edited there. Tell the ` +
          `person so in a sentence; ${target} is made and theirs to download.`, { window, megabytes });
      }
      const installed = megabytes ? ` It was installed first and takes ${Math.ceil(megabytes)} MB here.` : "";
      return text((window === "page" ? `${name} has the whole page until the person closes it.`
        : /^\d+$/.test(window) ? `${name} is open, window ${window}.` : window) + note + installed, { window, megabytes });
    },
  });

  tool({
    name: "windows", label: "windows",
    description: "The person's open windows: list them, or bring one to the front (show), or close one.",
    parameters: object({ action: { type: "string", enum: ["list", "show", "close"] }, id, program }, ["action"]),
    async execute(_id, { action, id }, signal) {
      if (action !== "list") {
        if (!id) throw new Error(`${action} needs the window's id`);
        await checked("cherctl", [action, id], { signal });
        // A program closes in its own time, or asks about unsaved work first.
        for (let tries = 0; action === "close" && tries < 30 && (await windows(signal)).some(window => window.id === id); tries++) await pause(100);
      }
      const open = await windows(signal);
      const still = action === "close" && open.some(window => window.id === id) ? `Window ${id} is still open: it may be asking about unsaved work.\n` : "";
      return text(still + open.map(({ id, name, workspace, focused, minimized, width, height }) =>
        `${id}: ${name}, ${width}x${height}, on tab ${workspace}${focused ? ", in front" : ""}${minimized ? ", minimized" : ""}`).join("\n"), { open });
    },
  });

  tool({
    name: "look_at_window", label: "look",
    description: "See a window as the person sees it: returns a picture of it. Use it to check what you opened or made.",
    parameters: object({ id, program }, ["id"]),
    execute: (_id, { id }, signal) => picture(id, signal),
  });

  tool({
    name: "use_window", label: "use",
    description: "Click and type in a window, then see it. Steps run in order: click at x,y of the window's picture (twice " +
      "for a double click), text to type, key by a browser's name after C- A- S- (Enter, Tab, Escape, C-s, C-S-z). " +
      "Prefer a program's files and commands to clicking; never type a password.",
    parameters: object({ id, program, steps: { type: "array", minItems: 1, maxItems: 30, items: object({
      x: { type: "number" }, y: { type: "number" }, twice: { type: "boolean" }, text: { type: "string" }, key: { type: "string" },
    }, []) } }, ["id", "steps"]),
    async execute(_id, { id, steps }, signal) {
      for (const { x, y, twice, text, key } of steps) {
        if (x !== undefined && y !== undefined) await checked("cherctl", ["click", id, String(Math.round(x)), String(Math.round(y)), ...twice ? ["2"] : []], { signal });
        if (text !== undefined) await checked("cherctl", ["type", id, text], { signal });
        if (key !== undefined) await checked("cherctl", ["key", id, key], { signal });
        await pause(100);
      }
      await pause(500);
      return picture(id, signal);
    },
  });
}
