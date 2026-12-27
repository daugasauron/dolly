import assert from "node:assert/strict";
import { readdir, readFile } from "node:fs/promises";
import { resolve } from "node:path";
import test from "node:test";

// The browser APIs the trusted JavaScript calls, by where it lives: each host
// module's directory, the page's code and the site's. The review map
// (docs/browser-boundary.md, Authority) says what each grants; a call that is
// not in its row here fails, and so does a row nothing calls any more, so a
// change to either is a change to both.
const allowed = {
  audio: ["AudioContext", "audioWorklet", "AudioWorkletNode", "navigator.userActivation"],
  build: ["fetch"],
  clipboard: ["navigator.clipboard", "navigator.userActivation"],
  display: ["navigator.clipboard", "OffscreenCanvas", "transferControlToOffscreen", "URL.createObjectURL"],
  download: ["URL.createObjectURL", "click()"],
  dso: ["fetch"],
  gpu: ["navigator.gpu", "Worker", "transferControlToOffscreen"],
  html: ["fetch", "createImageBitmap", "URL.createObjectURL", "click()"],
  href: ["navigator.userActivation"],
  http: ["fetch"],
  input: ["navigator.clipboard", "requestPointerLock"],
  microphone: ["navigator.mediaDevices", "AudioContext", "audioWorklet", "AudioWorkletNode"],
  motion: ["device orientation", "a permission prompt", "navigator.maxTouchPoints"],
  packages: ["fetch", "URL.createObjectURL"],
  runtime: ["Worker", "time zone", "navigator.hardwareConcurrency"],
  snapshot: ["navigator.storage", "navigator.serviceWorker", "indexedDB", "caches", "fetch"],
  stack: ["fetch"],
  threads: ["fetch"],
  upload: ["file picker"],
  page: ["fetch", "Worker", "navigator.storage", "navigator.locks", "requestFullscreen", "URL.createObjectURL"],
  site: ["fetch", "Worker", "sessionStorage", "window.open", "URL.createObjectURL", "indexedDB", "click()",
    "navigator.serviceWorker", "navigator.storage", "navigator.gpu", "navigator.connection"],
};

// What a browser global grants, as the code names it: a call or a constructor.
const capabilities = {
  "fetch": /(?<![\w.])fetch\s*\(|globalThis\.fetch\b/,
  "Worker": /\bnew\s+(?:Shared)?Worker\s*\(/,
  "XMLHttpRequest": /\bXMLHttpRequest\b/,
  "WebSocket": /\bWebSocket\b/,
  "RTCPeerConnection": /\bRTC\w+\b/,
  "EventSource": /\bEventSource\b/,
  "BroadcastChannel": /\bBroadcastChannel\b/,
  "indexedDB": /\bindexedDB\b/,
  "caches": /(?<![\w.])caches\./,
  "localStorage": /\blocalStorage\b/,
  "sessionStorage": /\bsessionStorage\b/,
  "AudioContext": /\bnew\s+(?:Offline)?AudioContext\b/,
  "audioWorklet": /\.audioWorklet\b/,
  "AudioWorkletNode": /\bnew\s+AudioWorkletNode\b/,
  "createImageBitmap": /\bcreateImageBitmap\s*\(/,
  "OffscreenCanvas": /\bnew\s+OffscreenCanvas\b/,
  "transferControlToOffscreen": /\.transferControlToOffscreen\s*\(/,
  "requestPointerLock": /\.requestPointerLock\s*\(/,
  "requestFullscreen": /\.requestFullscreen\s*\(/,
  "URL.createObjectURL": /\bURL\.createObjectURL\s*\(/,
  "window.open": /\bwindow\.open\s*\(|(?<![\w.])open\s*\(\s*["'`]/,
  "click()": /\.click\s*\(\s*\)/,
  "file picker": /type=["']?file\b|\bshow(?:Open|Save)FilePicker\b|\bshowDirectoryPicker\b/,
  "Notification": /\bNotification\b/,
  "navigator.sendBeacon": /\bnavigator\.sendBeacon\b/,
  "device orientation": /["'`]device(?:orientation|motion)|\bDevice(?:Orientation|Motion)Event\b/,
  "a permission prompt": /\.requestPermission\b/,
  "time zone": /\.timeZone\b|\bgetTimezoneOffset\b/,
  // Text run as code: allowed in no row.
  "eval": /(?<![\w.])eval\s*\(/,
  "Function": /(?<![\w.])Function\s*\(/,
  "importScripts": /\bimportScripts\b/,
  "string timer": /\bset(?:Timeout|Interval)\s*\(\s*["'`]/,
};
// Every member of navigator is one row of its own: navigator.gpu, navigator.clipboard, ...
const navigatorMember = /\bnavigator\.(\w+)/g;

const project = resolve(import.meta.dirname, "..");

// The file's code without its comments, which name APIs they do not call.
const code = text => text.replace(/\/\*[\s\S]*?\*\//g, "").replace(/(^|[^:"'`\\])\/\/[^\n]*/g, "$1");

async function scripts(directory) {
  const entries = await readdir(resolve(project, directory), { withFileTypes: true });
  return entries.filter(entry => entry.isFile() && entry.name.endsWith(".mjs")).map(entry => `${directory}/${entry.name}`);
}

// Each place's files, their code without comments.
async function places() {
  const places = new Map();
  const add = async (place, file) => places.set(place,
    [...places.get(place) ?? [], { file, text: code(await readFile(resolve(project, file), "utf8")) }]);
  for (const entry of await readdir(resolve(project, "host"), { withFileTypes: true })) {
    if (entry.isDirectory()) for (const file of await scripts(`host/${entry.name}`)) await add(entry.name, file);
    else if (entry.name.endsWith(".mjs")) await add("host", `host/${entry.name}`);
  }
  for (const directory of ["page", "site"]) for (const file of await scripts(directory)) await add(directory, file);
  return places;
}

async function calls() {
  const found = new Map();
  for (const [place, files] of await places()) {
    const used = new Map();
    for (const { file, text } of files) {
      for (const [capability, pattern] of Object.entries(capabilities)) if (pattern.test(text)) used.set(capability, file);
      for (const [, member] of text.matchAll(navigatorMember)) used.set(`navigator.${member}`, file);
    }
    found.set(place, used);
  }
  return found;
}

test("each module, the page and the site call only the browser APIs of their row", async () => {
  const found = await calls(), outside = [], unused = [];
  for (const [place, used] of found) {
    for (const [capability, file] of used) if (!(allowed[place] ?? []).includes(capability)) outside.push(`${file}: ${capability}`);
  }
  for (const [place, capabilities] of Object.entries(allowed)) {
    for (const capability of capabilities) if (!found.get(place)?.has(capability)) unused.push(`${place}: ${capability}`);
  }
  assert.deepEqual({ outside, unused }, { outside: [], unused: [] },
    "calls outside their row of the table (docs/browser-boundary.md says what each grants), and rows nothing calls");
});

// The DOM and code sinks the trusted JavaScript writes, how often, by place:
// markup, a URL, an attribute, a module, a style. A count that changes is a
// sink to read again for what reaches it from the guest.
const sinkCounts = {
  host: { "import(": 3 },
  build: { "innerHTML": 1, "import(": 1, "replaceSync": 1 },
  display: { "createObjectURL": 1 },
  download: { ".href =": 1, "setAttribute(": 1, "createObjectURL": 1 },
  gpu: { "setAttribute(": 1, "cssText": 1 },
  href: { ".href =": 1 },
  html: { "srcdoc": 1, "DOMParser": 1, ".href =": 1, "setAttribute(": 9, "createObjectURL": 1, "replaceSync": 2 },
  input: { "cssText": 2 },
  microphone: { "setAttribute(": 1 },
  packages: { "createObjectURL": 1 },
  snapshot: { "insertAdjacentHTML": 1, ".href =": 1, "location.": 2 },
  upload: { "innerHTML": 1, "cssText": 1 },
  page: { "setAttribute(": 5, "location.": 1, "import(": 4, "createObjectURL": 3, "replaceSync": 2, "cssText": 2 },
  site: { ".href =": 3, "setAttribute(": 3, "window.open": 2, "location.": 12, "import(": 14, "createObjectURL": 2, "replaceSync": 2 },
};

const sinks = {
  "innerHTML": /\.innerHTML\s*\+?=(?!=)/g,
  "outerHTML": /\.outerHTML\s*\+?=(?!=)/g,
  "insertAdjacentHTML": /\.insertAdjacentHTML\s*\(/g,
  "srcdoc": /\.srcdoc\s*=(?!=)|["']srcdoc["']/g,
  "document.write": /\bdocument\.write(?:ln)?\s*\(/g,
  "createContextualFragment": /\.createContextualFragment\s*\(/g,
  "setHTMLUnsafe": /\b(?:set|parse)HTMLUnsafe\s*\(/g,
  "DOMParser": /\bnew\s+DOMParser\b/g,
  ".href =": /\.href\s*=(?!=)/g,
  ".src =": /\.src\s*=(?!=)/g,
  "setAttribute(": /\.setAttribute(?:NS)?\s*\(/g,
  "window.open": /\bwindow\.open\s*\(/g,
  "location.": /(?<![\w$])location\.\w+|\.location\s*=(?!=)/g,
  "import(": /\bimport\s*\(/g,
  "createObjectURL": /\bURL\.createObjectURL\s*\(/g,
  "replaceSync": /\.replaceSync\s*\(/g,
  "cssText": /\.cssText\s*\+?=(?!=)/g,
};

// The sinks that parse markup into the live page, up to their argument. The
// argument is a literal, or a const of the same file that is one, and it
// interpolates nothing but these constants. (DOMParser parses html@0's guest
// markup into a document without a browsing context, which copies an allowlist.)
const markupArgument = /\.(?:inner|outer)HTML\s*\+?=\s*|\.srcdoc\s*=\s*|\.setAttribute\(\s*["']srcdoc["']\s*,\s*|\.insertAdjacentHTML\(\s*["']\w+["']\s*,\s*|\b(?:document\.writeln?|\.createContextualFragment|\.setHTMLUnsafe)\(\s*/g;
const markupConstants = [];
const literal = /^(["'])(?:\\.|(?!\1)[^\\\n])*\1|^`(?:\\.|[^\\`])*`/;

function markup(text, start) {
  const name = /^([A-Za-z_$][\w$]*)\s*[;,)]/.exec(text.slice(start))?.[1];
  const definition = name && new RegExp(`\\bconst\\s+${name.replace("$", "\\$")}\\s*=\\s*`).exec(text);
  if (name && !definition) return undefined;
  return literal.exec(text.slice(definition ? definition.index + definition[0].length : start))?.[0];
}

test("each place writes the DOM and code sinks of its row, markup only as constants", async () => {
  const found = await places(), counted = [], unconstant = [];
  for (const place of Object.keys(sinkCounts)) if (!found.has(place)) counted.push(`${place}: no such place`);
  for (const [place, files] of found) {
    for (const [sink, pattern] of Object.entries(sinks)) {
      const where = files.map(({ file, text }) => [file, text.match(pattern)?.length ?? 0]).filter(([, count]) => count);
      const count = where.reduce((sum, [, count]) => sum + count, 0), row = sinkCounts[place]?.[sink] ?? 0;
      if (count !== row) counted.push(`${place} ${sink}: ${count}, row ${row} (${where.map(([file, count]) => `${file} ${count}`).join(", ")})`);
    }
    for (const { file, text } of files) for (const match of text.matchAll(markupArgument)) {
      const argument = markup(text, match.index + match[0].length);
      const interpolated = [...argument?.matchAll(/\$\{([^}]*)\}/g) ?? []].map(([, expression]) => expression.trim());
      if (!argument || interpolated.some(expression => !markupConstants.includes(expression))) unconstant.push(`${file}: ${match[0].trim()}`);
    }
  }
  assert.deepEqual({ counted, unconstant }, { counted: [], unconstant: [] },
    "sink counts that differ from their row, and markup sinks given anything but a constant");
});
