// A file dropped on the page: the user's own choice of it, as the picker's is. A program that waits in the picker gets
// the first. For each other the Worker starts the image's own `upload` on the directory an image's first process
// starts in, and that program's request takes it (docs/browser-boundary.md, upload@0).
import { waitingPicker } from "./transport.mjs";

const carriesFiles = event => event.dataTransfer?.types.includes("Files") === true;

export const DROP_DIRECTORY = "/workspace", MAX_DROPPED = 100;
const COMMAND = ["/bin/upload", `${DROP_DIRECTORY}/`];
const mebibytes = bytes => (bytes / 1048576).toFixed(1);
const longest = 255; // What the filesystem takes, NAME_MAX, in UTF-8.

// "report.pdf", "report (1).pdf": the names tried in turn, as a browser names its downloads.
export function numbered(name, count) {
  if (count === 0) return name;
  const dot = name.lastIndexOf(".");
  return dot > 0 ? `${name.slice(0, dot)} (${count})${name.slice(dot)}` : `${name} (${count})`;
}
const usableName = name => name !== "" && name !== "." && name !== ".." && !/[/\0]/.test(name) &&
  new TextEncoder().encode(numbered(name, 99)).length <= longest;

// The page's side: the sign while files are over it, and what became of each, by the names as text.
export function pageDrops({ mount, keyboard, indicators, send }) {
  const listening = new AbortController(), listen = { capture: true, signal: listening.signal };
  const element = (tag, properties = {}, ...children) => {
    const node = Object.assign(document.createElement(tag), properties);
    node.append(...children);
    return node;
  };
  const sign = mount.appendChild(element("div", { id: "drop-sign", className: "dolly-ui", popover: "manual" }));
  // A popover lies over an open dialog, the picker's.
  sign.style.cssText = "position:fixed;margin:0;padding:1rem;align-content:center;text-align:center;pointer-events:none;" +
    "font-size:20px;border:3px solid var(--dolly-ui-accent);background:color-mix(in srgb, var(--dolly-ui-background) 95%, transparent)";
  const panel = indicators.corner("bottom-left").appendChild(element("ul", { id: "dropped-files", className: "page-indicator", hidden: true, role: "status", ariaLabel: "Files dropped here" }));
  panel.style.borderColor = "var(--dolly-ui-accent)";
  let outstanding = 0, running = null, ready = false, leaving;

  const button = (textContent, press) => element("button", { type: "button", textContent, onclick() { press(); keyboard?.focus({ preventScroll: true }); } });
  function shown() {
    panel.hidden = panel.childElementCount === 0;
    indicators.hold("upload", !panel.hidden);
  }
  function remove(item) { item.remove(); shown(); }
  function line(text) {
    const item = element("li", {}, element("span", { textContent: text }), button("Dismiss", () => remove(item)));
    panel.append(item);
    shown();
    return item;
  }
  // What did not go well stays until it is read.
  function refuse(text) { line(text).style.color = "var(--dolly-ui-alert)"; }
  // What did shows in one line, however many files, until ten seconds after the last.
  let arrived, arrivals = 0, clearing;
  function say(name) {
    if (!arrived?.isConnected) { arrivals = 0; arrived = line(""); }
    arrivals++;
    arrived.firstChild.textContent = arrivals === 1 ? `${name} is in ${DROP_DIRECTORY}` : `${name} and ${arrivals - 1} more are in ${DROP_DIRECTORY}`;
    clearTimeout(clearing);
    clearing = setTimeout(remove, 10_000, arrived);
  }
  function hideSign() { clearTimeout(leaving); if (sign.matches(":popover-open")) sign.hidePopover(); }
  function showSign(text) {
    const { left, top, width, height } = mount.getBoundingClientRect();
    sign.textContent = text;
    Object.assign(sign.style, { left: `${left}px`, top: `${top}px`, width: `${width}px`, height: `${height}px` });
    if (!sign.matches(":popover-open")) sign.showPopover();
    clearTimeout(leaving);
    leaving = setTimeout(hideSign, 1000); // A drag that ended elsewhere tells nobody.
  }

  mount.addEventListener("dragover", event => {
    if (!ready || !carriesFiles(event)) return;
    event.preventDefault();
    event.dataTransfer.dropEffect = "copy";
    showSign(waitingPicker(mount) ? "Drop to give the program this file" : `Drop to put it into ${DROP_DIRECTORY}`);
  }, listen);
  mount.addEventListener("dragleave", event => { if (!mount.contains(event.relatedTarget)) hideSign(); }, listen);
  mount.addEventListener("drop", event => {
    hideSign();
    if (!ready || !carriesFiles(event)) return;
    event.preventDefault();
    let files = [];
    for (const item of event.dataTransfer.items) {
      if (item.kind !== "file") continue;
      const folder = item.webkitGetAsEntry?.()?.isDirectory, file = item.getAsFile();
      if (folder) refuse(`${file?.name ?? "That"} is a folder: drop its files, or one archive of them`);
      else if (file) files.push(file);
    }
    files = files.filter(file => usableName(file.name) || refuse(`${file.name.slice(0, 40)}… was not taken: no file here can have that name`));
    if (outstanding + files.length > MAX_DROPPED) return refuse(`More than ${MAX_DROPPED} files at once: drop fewer, or one archive of them`);
    if (files.length && waitingPicker(mount)?.(files[0])) files.shift();
    if (!files.length) return;
    outstanding += files.length;
    send({ type: "upload-dropped", files });
    keyboard?.focus({ preventScroll: true });
  }, listen);

  return {
    ready() { ready = true; },
    claims: event => panel.contains(event.target),
    messages: {
      // The file a program is about to take or takes: its name, how much of it went and how many wait after it.
      "upload-dropping"({ name, sent, size, waiting }) {
        if (!running) {
          const words = element("span"), progress = element("progress");
          running = element("li", { words, progress }, words, element("span", { className: "dolly-ui" }, progress), button("Cancel", () => send({ type: "upload-drop-cancel" })));
          running.style.flexWrap = "wrap";
          panel.prepend(running);
          shown();
        }
        running.words.textContent = `${name}: ${mebibytes(sent)} of ${mebibytes(size)} MiB${waiting ? `, ${waiting} more after it` : ""}`;
        running.progress.max = size || 1;
        running.progress.value = sent;
      },
      "upload-drop-ended"({ name, outcome, count }) {
        outstanding -= count;
        if (outcome === "in") say(name);
        else if (outcome === "cancelled") setTimeout(remove, 5000, line(`${name} was cancelled`));
        else refuse(outcome);
        if (running && outstanding === 0) { running.remove(); running = null; shown(); }
      },
    },
    dispose() { listening.abort(); clearTimeout(clearing); hideSign(); sign.remove(); panel.remove(); indicators.hold("upload", false); },
  };
}

// The Worker's side: one file after the other. `transport.offered` is the file the next request takes, once.
export function workerDrops({ transport, spawn, send }) {
  let queue = [], working = false, cancelled = false, emptied = 0;
  // Resolves to what the page says of it: outcome "in" or "cancelled" and its name, or a sentence.
  async function put(file) {
    for (let count = 0, unasked = 0; count < 100;) {
      const name = numbered(file.name, count);
      const progress = sent => send({ type: "upload-dropping", name, sent, size: file.size, waiting: queue.length });
      const offer = { file: count ? new File([file], name) : file, taken: false, name: undefined, unreadable: false, sent: undefined, progress };
      // Another program's transfer first: the kernel has one mailbox.
      await transport.idle();
      if (cancelled) break;
      progress(0);
      transport.offered = offer;
      let status;
      try { ({ status } = await spawn(COMMAND)); }
      catch { return { outcome: `${name} was not taken: no program could be started for it` }; }
      finally { transport.offered = null; }
      if (cancelled) break;
      if (offer.taken && status === 0) return { name, outcome: "in" };
      if (!offer.taken) {
        if (status === 126 || status === 127) return { outcome: `${name} was not taken: this image has no upload command` };
        // Another program's request was in the way.
        if (++unasked === 5) return { outcome: `${name} was not taken: the upload command ended with status ${status}` };
        await new Promise(resolve => setTimeout(resolve, 200));
      } else if (offer.unreadable) return { outcome: `${name} was not taken: the browser could not read it` };
      else if (transport.refusedName(offer)) count++; // A file there has that name.
      else return { outcome: `${name} was not put into ${DROP_DIRECTORY}: ${offer.sent < file.size
        ? `writing stopped after ${mebibytes(offer.sent)} of ${mebibytes(file.size)} MiB` : "it could not be written there"}` };
    }
    return cancelled ? { name: file.name, outcome: "cancelled" } : { outcome: `${file.name} was not put into ${DROP_DIRECTORY}: a hundred files have that name` };
  }
  return {
    async add(files) {
      queue.push(...files.filter(file => file instanceof File));
      if (working) return;
      working = true;
      for (let file; (file = queue.shift());) {
        cancelled = false;
        emptied = 0;
        const ended = await put(file);
        // A cancel ends those that waited too, also those dropped meanwhile.
        send({ type: "upload-drop-ended", ...ended, count: 1 + emptied });
      }
      working = false;
    },
    // Ends everything dropped and not yet in. A program that was started and has not asked yet is refused once.
    cancel() {
      if (!working) return;
      emptied += queue.length;
      queue = [];
      cancelled = true;
      if (transport.offered) transport.offered.file = null;
      if (transport.active?.offer) transport.active.controller.abort();
    },
  };
}
