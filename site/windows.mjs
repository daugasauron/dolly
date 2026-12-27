// The front page's windows: a link marked data-window opens the page it leads to in a window over
// this one, a frame with a bar (title, a tab of its own, large, close). Without this script, with a
// modifier key or the middle button it is a link as any other. Nothing is loaded before a click;
// closing removes the frame, whose page then ends its Workers (page/browser.mjs, pagehide).
// Several stay open side by side; on a small screen one covers the page (windows.css).
// Each window is one step of the browser's history, whose address stays: Back closes the newest.
import { isolated } from "./isolation.mjs";
import { refuseDrops } from "../page/file-drops.mjs";
import { webgpuBrowsers } from "./webgpu-browsers.mjs";

// Beside a window a dropped file would replace this page, and end what runs in its windows.
refuseDrops(window);

document.head.appendChild(Object.assign(document.createElement("link"),
  { rel: "stylesheet", href: new URL("windows.css", import.meta.url).href }));
const EDGES = ["n", "e", "s", "w", "ne", "nw", "se", "sw"];
const SMALLEST = { width: 260, height: 160 }, BAR = 34;
const open = []; // the oldest first
// A page loaded anew stands on the step of a window it no longer has; the next window's step would look the same.
if (history.state?.dollyWindows) history.replaceState(null, "");
let front, raised = 0;

const element = (tag, properties, ...children) => {
  const made = Object.assign(document.createElement(tag), properties);
  made.append(...children);
  return made;
};
const button = (textContent, title, onclick, className = "") => element("button", { type: "button", textContent, title, ariaLabel: title, onclick, className });
// The bar's signs, drawn, so that they are of one size and weight.
const SIGNS = { tab: "M6.5 3.5h-3v9h9v-3M9 3.5h3.5V7M12.5 3.5 7 9", large: "M3.5 3.5h9v9h-9z", window: "M3.5 6.5h6v6h-6zM6.5 6.5v-3h6v6h-3", close: "m3.5 3.5 9 9m0-9-9 9" };
function sign(name) {
  const [svg, path] = ["svg", "path"].map(kind => document.createElementNS("http://www.w3.org/2000/svg", kind));
  svg.setAttribute("viewBox", "0 0 16 16");
  path.setAttribute("d", SIGNS[name]);
  svg.append(path);
  return svg;
}
const clamp = (value, low, high) => Math.max(low, Math.min(high, value));

function place(view, { x, y, width, height }) {
  width = Math.max(SMALLEST.width, width), height = Math.max(SMALLEST.height, height);
  // The bar stays where a pointer reaches it.
  x = clamp(x, 80 - width, innerWidth - 80), y = clamp(y, 0, innerHeight - BAR);
  // On whole pixels: a border between two is drawn pale.
  [x, y, width, height] = [x, y, width, height].map(Math.round);
  view.box = { x, y, width, height };
  Object.assign(view.section.style, { left: `${x}px`, top: `${y}px`, width: `${width}px`, height: `${height}px` });
}

function raise(view) {
  front = view;
  for (const { section } of open) section.classList.toggle("front", section === view.section);
  view.section.style.zIndex = 100 + ++raised;
}

// At a SIDE, "left" or "right" half or "large", all of the page: windows.css gives it that place, and view.box keeps its own.
function put(view, side) {
  if (view.side) view.section.classList.remove(view.side);
  if (side) view.section.classList.add(side);
  view.side = side;
  const large = side === "large";
  view.size.title = view.size.ariaLabel = large ? "As a window" : "Large";
  view.size.replaceChildren(sign(large ? "window" : "large"));
}
// A bar let go at the page's left, right or upper edge puts its window there; dragged off, the window has its own size again.
const NEAR = 10, small = matchMedia("(max-width: 700px), (max-height: 500px)"); // As in windows.css.
const target = element("div", {});
function sideUnder({ clientX, clientY }) {
  if (small.matches) return undefined;
  return clientX < NEAR ? "left" : clientX >= document.documentElement.clientWidth - NEAR ? "right" : clientY < NEAR ? "large" : undefined;
}
function moveByBar(view, bar) {
  let side, before;
  const show = to => {
    side = to;
    target.className = `dolly-window-target ${to}`;
    // In its window, with which it goes: Back may close that while the bar is held.
    if (side) view.section.append(target); else target.remove();
  };
  drag(view, bar, (box, dx, dy, event) => {
    if (Math.hypot(dx, dy) < NEAR && view.side) return;
    if (view.side) put(view);
    before = box;
    place(view, { ...box, x: box.x + dx, y: box.y + dy });
    show(Math.hypot(dx, dy) < NEAR ? undefined : sideUnder(event));
  }, () => {
    if (!side) return;
    place(view, before);
    put(view, side);
  }, () => show());
}

// A drag from HANDLE: change(box, dx, dy, event) places the window, from the box it had at the press. The handle holds
// the pointer, so the frames under it see none of it. `dropped` is for its end by the pointer's own, `ended` for any.
function drag(view, handle, change, dropped = () => {}, ended = () => {}) {
  // Not the browser's own drag, of a selection, which takes the pointer away.
  handle.addEventListener("mousedown", event => event.preventDefault());
  handle.addEventListener("pointerdown", event => {
    if (event.button !== 0 || event.target.closest("a, button")) return;
    view.frame.focus();
    const { clientX, clientY } = event, now = view.section.getBoundingClientRect(), { box, side } = view;
    // From a side the window's own box starts there, its bar under the pointer.
    const from = side ? { ...box, x: clientX - (clientX - now.x) / now.width * box.width, y: now.y } : box;
    const move = at => change(from, at.clientX - clientX, at.clientY - clientY, at);
    handle.setPointerCapture(event.pointerId);
    handle.addEventListener("pointermove", move);
    const up = event => { move(event); dropped(); };
    handle.addEventListener("pointerup", up, { once: true });
    handle.addEventListener("lostpointercapture", () => {
      handle.removeEventListener("pointermove", move);
      handle.removeEventListener("pointerup", up);
      ended();
    }, { once: true });
  });
}

function resized(edge, { x, y, width, height }, dx, dy) {
  const west = edge.includes("w"), north = edge.includes("n");
  const wide = Math.max(SMALLEST.width, width + (west ? -dx : edge.includes("e") ? dx : 0));
  const high = Math.max(SMALLEST.height, height + (north ? -dy : edge.includes("s") ? dy : 0));
  return { x: west ? x + width - wide : x, y: north ? y + height - high : y, width: wide, height: high };
}

// A line under the bar, in place of the one before it.
function say(view, text, ...buttons) {
  view.note?.remove();
  view.note = text && element("p", { role: "alert" }, element("span", { textContent: text }), ...buttons);
  if (text) view.section.querySelector("header").after(view.note);
}

// Whether the frame's page would ask before it is left: work no save holds (site/route.mjs, host/snapshot/ui.mjs).
// A page that was refused has no document, and in Chrome its window may not be touched.
function unsaved({ frame }) {
  return frame.contentDocument !== null && !frame.contentWindow.dispatchEvent(new Event("beforeunload", { cancelable: true }));
}

function remove(view) {
  open.splice(open.indexOf(view), 1);
  view.section.remove();
  const next = open.at(-1);
  if (next) {
    raise(next);
    next.frame.focus();
  } else {
    front = undefined;
    visualViewport?.removeEventListener("resize", viewport);
    view.opener?.focus({ preventScroll: true });
    // A phone turned under the window laid the page out anew: what was tapped is somewhere else.
    if (view.turned) view.opener?.scrollIntoView({ block: "nearest" });
  }
}

// The history has one step for each open window. A step back comes only after a while, and a window
// opened meanwhile gets its step then: popstate.
let returning = false;
const steps = () => history.state?.dollyWindows ?? 0;
function matchSteps() {
  returning = steps() > open.length;
  if (returning) history.back();
  else if (steps() < open.length) {
    // A step back closes a window; it does not scroll the page to where it was at the step's making.
    history.scrollRestoration = "manual";
    history.pushState({ dollyWindows: open.length }, "");
  }
}

// By its button.
function close(view) {
  remove(view);
  if (!returning) matchSteps();
}

function ask(view, closing) {
  if (!unsaved(view)) return closing();
  say(view, "Close without saving?", button("Close", "Close without saving", closing), button("Keep open", "Keep open", () => {
    say(view);
    view.frame.focus();
  }));
  raise(view);
  view.note.querySelector("button:last-child").focus();
}

addEventListener("popstate", () => {
  if (returning) matchSteps();
  else while (open.length > steps()) {
    const view = open.at(-1);
    if (!unsaved(view)) { remove(view); continue; }
    // Back is asked about too, and its step is there again.
    matchSteps();
    ask(view, () => close(view));
    return;
  }
  // WebKit scrolls after this event, by what is set then.
  setTimeout(() => { if (!open.length) history.scrollRestoration = "auto"; }, 300);
});

// Above a phone's keyboard, where the browser does not resize the page for it.
const viewport = () => document.documentElement.style.setProperty("--dolly-windows-height", `${visualViewport.height * visualViewport.scale}px`);

const SHORT = "It did not start; the browser may be short of memory. Close another window, then try again.";
function notStarted(view, text = open.length > 1 ? SHORT : "It did not start.") {
  view.section.querySelector(".still")?.remove();
  say(view, text, button("Try again", "Try again", () => again(view)));
}
function again(view) {
  say(view);
  show(view);
  conceal(view);
  view.frame.focus();
}

// Another try is refused too (WebKit, after a dozen or more starts: 4 of 4); a new tab starts it.
function refused(view) {
  view.section.querySelector(".still")?.remove();
  say(view, "The browser has no memory left for this tab. Close the tab and open the page in a new one.");
}

// Its page was refused, or does not say a word. Should it come after all, the sentence goes (attach).
function lost(view) {
  if (view.lost) return;
  notStarted(view, "Its page did not load.");
  view.lost = true;
}

// What the frame's page tells: a press in it brings its window to the front, a link in it leaves by
// a tab of its own, and an image that did not start is said in the window's own words.
function attach(view) {
  const { frame } = view, page = frame.contentDocument;
  if (!page) return lost(view);
  // Which graphics card it is lies over the program's picture in a window; that there is none stays.
  const quiet = new frame.contentWindow.CSSStyleSheet();
  quiet.replaceSync('#gpu-status:not([data-gpu="unavailable"]) { display: none !important; }');
  page.adoptedStyleSheets.push(quiet);
  frame.contentWindow.addEventListener("pointerdown", () => raise(view), { capture: true, passive: true });
  // Every other key is the program's, Tab and Escape too: this one leads out to the bar, Tab back in.
  frame.contentWindow.addEventListener("keydown", event => {
    if (!event.ctrlKey || !event.shiftKey || event.altKey || event.metaKey || event.code !== "KeyX") return;
    event.preventDefault();
    event.stopImmediatePropagation();
    frame.blur(); // In Firefox Close is still the focused element after Tab led from it into the frame.
    view.section.querySelector("header .close").focus();
  }, { capture: true });
  // An image that becomes ready takes the keys of its page: they stay with the window in front.
  frame.contentWindow.addEventListener("focus", () => {
    if (front && front !== view && open.includes(front)) front.frame.focus();
  });
  // A program that turns its view by the mouse holds it: it reaches the bar only after the browser's own key.
  const held = () => { view.held.hidden = !page.pointerLockElement; };
  page.addEventListener("pointerlockchange", held);
  held();
  page.addEventListener("click", event => {
    const link = event.target.closest?.("a[href]");
    // The way back of a page that cannot run here (needs-webgpu.mjs) is to this one.
    if (link?.dataset.back !== undefined) {
      event.preventDefault();
      return close(view);
    }
    if (link && !link.target && link.href !== frame.contentWindow.location.href) link.target = "_blank";
  }, { capture: true });
  const { dataset } = page.documentElement;
  let silent;
  const status = () => {
    if (!dataset.dollyStatus) return;
    clearTimeout(silent);
    if (dataset.dollyStatus === "failed") {
      if (page.body.textContent.includes("the browser refused the kernel")) refused(view); else notStarted(view);
    }
    else if (view.lost) {
      say(view);
      if (view.still !== undefined) cover(view);
    }
    view.lost = false;
  };
  new MutationObserver(status).observe(page.documentElement, { attributeFilter: ["data-dolly-status"] });
  status();
  stands(view);
  // Its page is here, but not even fetching its image: its own scripts did not come yet.
  if (!dataset.dollyStatus) silent = setTimeout(() => {
    if (view.frame === frame && (view.still !== undefined || view.section.querySelector(".still")) && view.section.isConnected) lost(view);
  }, SILENT);
  if (view.still !== undefined) demoEnds(view);
}

// WebKit now and then leaves a start standing before its kernel (tasks/20261225-075217-one-site).
// It waits for two small files there: once they are here too, it is not the connection.
function stands(view) {
  const { contentWindow: inside, contentDocument: page } = view.frame;
  let stood = 0, enough = Infinity;
  const watch = inside.setInterval(() => {
    if (!["loading", undefined].includes(page.documentElement.dataset.dollyStatus)) return inside.clearInterval(watch);
    stood = page.body.innerText.trimEnd().endsWith("creating wasm64 userspace kernel...") ? stood + 1 : 0;
    if (stood === 10) Promise.all(["../dist/dolly.wasm", "../host/runtime/grower.mjs"].map(async file => (await fetch(new URL(file, import.meta.url))).arrayBuffer()))
      .then(() => { enough = stood + 5; }, () => {});
    if (stood < enough || view.lost) return;
    notStarted(view, "Its start stands still.");
    view.lost = true;
  }, 1000);
}

// A picture over the frame, or PICTURE "" the colours it has on the page while it loads.
function layer(view, picture, ...children) {
  const still = element("div", { className: "still" }, ...picture ? [element("img", { src: picture, alt: "" })] : [], ...children);
  still.style.background = view.ground;
  view.frame.after(still);
  return still;
}

// Whether PAGE has the picture URL, asked of an image of its own: Firefox lists no fetch that an earlier window began.
const pictures = new WeakMap();
function arrived(page, url) {
  if (!pictures.has(page)) pictures.set(page, new Map());
  const known = pictures.get(page);
  if (!known.has(url)) known.set(url, Object.assign(new page.defaultView.Image(), { src: url }));
  return known.get(url).complete;
}

// Whether PAGE shows its first picture: one of its own, with none still on its way, or, on a page that
// has none, its program's: an image that is ready may still start it.
function painted(page) {
  const inside = page.defaultView, { performance } = inside;
  const { dollyStatus } = page.documentElement?.dataset ?? {}, { __dolly: dolly } = inside;
  if (["failed", "exited"].includes(dollyStatus)) return true;
  if (dollyStatus === "ready" && dolly?.gpu?.stats?.presents > 0) return true;
  if (page.readyState === "loading" || !performance.getEntriesByName("first-contentful-paint").length) return false;
  const own = [...page.body.querySelectorAll("*")].filter(node => node.getClientRects().length).flatMap(node => [
    ...node.localName === "img" ? [node.hasAttribute("src") && node.complete] : [],
    ...[null, "::before", "::after"].flatMap(part => [...inside.getComputedStyle(node, part).backgroundImage.matchAll(/url\("(http[^"]+)"\)/g)])
      .map(([, url]) => arrived(page, url)),
  ]);
  return own.length > 0 && own.every(Boolean);
}

// The terminal is in the mode of a prompt, and no program has the input or a picture.
const prompts = ({ terminal, inputTransport, transport }) => terminal.foregroundPid() > 0 && !terminal.foregroundInterruptible() &&
  !inputTransport.leased() && !transport.graphicsActive();

// Whether the display's frame, ImageData, shows something: the first is often one dark field, or that and a bar.
export function drawn({ data }) {
  const field = (data.length >> 3) * 4, step = 97 * 4;
  let other = 0;
  for (let at = 0; at < data.length; at += step) if ([0, 1, 2].some(part => Math.abs(data[at + part] - data[field + part]) > 48)) other++;
  return other * step > data.length * 0.012;
}

// The card's picture, from the tap until the page in the frame has painted its own.
function bridge(view) {
  const still = layer(view, view.card), began = performance.now();
  let seen = 0, resting, asking = false, frame = false;
  const watch = setInterval(() => {
    // The window of a page that was refused may not be touched.
    const page = view.frame.contentDocument, dolly = page && view.frame.contentWindow.__dolly;
    const ready = page?.documentElement?.dataset.dollyStatus === "ready" && dolly, onDisplay = ready && dolly.transport.graphicsActive();
    if (onDisplay && !asking) {
      asking = true;
      dolly.frame().then(image => { frame = image !== null && drawn(image); }).catch(() => {}).finally(() => { asking = false; });
    }
    // Twice, so that what has come is on the screen.
    seen = page?.defaultView && (frame || painted(page)) ? seen + 1 : 0;
    // A shell that starts the program looks like its prompt: one that stands is one, and VIEW says where a prompt is all that comes.
    resting = onDisplay || (ready && prompts(dolly)) ? resting ?? performance.now() : undefined;
    const standing = performance.now() - resting > (view.prompt ? 100 : NEVER_DREW * 1000);
    if (still.isConnected && seen < 2 && !standing) {
      if (performance.now() - began > LONG && !still.querySelector(".line")) still.append(element("div", { className: "line", textContent: `Still loading ${view.title}` }));
      if (performance.now() - began > TOO_LONG && !still.querySelector("button")) still.querySelector(".line").append(button("Try again", "Try again", () => { still.remove(); again(view); }));
      return;
    }
    clearInterval(watch);
    still.remove();
  }, 50);
}
function conceal(view) {
  if (view.still !== undefined) cover(view); else if (view.card !== undefined) bridge(view);
}

// A demo's own picture over its frame, until its program has shown a frame on the graphics card or the
// image fails or ends (demoEnds). Time alone never uncovers it: the picture's line says that it still starts.
const SILENT = 15_000, LONG = 15_000, TOO_LONG = 120_000;
const noGpu = view => say(view, `This demo needs WebGPU, which this browser does not offer here. ${webgpuBrowsers}`);
function cover(view) {
  // A page that says it itself: needs-webgpu.mjs.
  if (!navigator.gpu && !view.asks) return noGpu(view);
  const text = element("span", { textContent: `Starting ${view.title}` }), line = element("div", { className: "line" }, text);
  const still = layer(view, view.still, line);
  const began = performance.now();
  const watch = setInterval(() => {
    const page = view.frame.contentDocument, status = page?.documentElement?.dataset.dollyStatus, waited = performance.now() - began;
    const unavailable = page?.querySelector("#gpu-status")?.dataset.gpu === "unavailable";
    const drawn = page && view.frame.contentWindow.__dolly?.gpu?.stats?.presents > 0;
    if (still.isConnected && !drawn && !unavailable && !["failed", "exited", "no-webgpu"].includes(status)) {
      if (waited > LONG) text.textContent = status === "ready" ? `${view.title} is loaded; its program still starts` : `Still loading ${view.title}`;
      if (waited > TOO_LONG && !line.querySelector("button")) line.append(button("Try again", "Try again", () => { still.remove(); again(view); }));
      return;
    }
    clearInterval(watch);
    still.remove();
    if (unavailable) noGpu(view);
  }, 100);
}

// A demo's program that ends, by itself or by a fault, leaves the image's shell: the window says so
// until a program draws again. It is known by the page's own state, for a few seconds on end: no picture,
// nobody has the input, and the terminal is in the mode of a prompt. Nothing is read by a press or a
// key: a program that starts slowly would take it.
const ENDED = 4, NEVER_DREW = 15;
function demoEnds(view) {
  const { frame } = view, page = frame.contentDocument;
  let ended = 0, said = false, drew = false;
  // The frame's own timer, which ends with it.
  frame.contentWindow.setInterval(() => {
    const canvas = page.querySelector("#gpu-display"), status = page.documentElement.dataset.dollyStatus, dolly = frame.contentWindow.__dolly;
    if (!navigator.gpu || !dolly || page.querySelector("#gpu-status")?.dataset.gpu === "unavailable") return;
    if (canvas && !canvas.parentElement.hidden) {
      if (said) say(view);
      said = false;
      drew = true;
      ended = 0;
      return;
    }
    ended = status === "exited" || (status === "ready" && prompts(dolly)) ? ended + 1 : 0;
    if (said || ended < (drew || status === "exited" ? ENDED : NEVER_DREW)) return;
    said = true;
    view.section.querySelector(".still")?.remove();
    say(view, "This demo has ended.", button("Start again", "Start again", () => again(view)),
      button("Close", "Close the window", () => close(view)));
  }, 1000);
}

// VIEW's page in a frame of its own, in place of the one before it.
function show(view) {
  const frame = element("iframe", { src: view.href, title: view.title });
  frame.addEventListener("load", () => attach(view));
  if (view.frame) view.frame.replaceWith(frame);
  view.frame = frame;
  view.lost = false;
  // Not every browser tells of a frame whose page was refused, so its address is asked too. No answer yet is no refusal.
  fetch(view.href, { method: "HEAD" }).then(({ ok }) => ok, () => false).then(ok => {
    if (!ok && view.frame === frame && view.section.isConnected && !frame.contentDocument?.documentElement?.dataset.dollyStatus) lost(view);
  });
}

// Opens HREF, a page of this site, in a window titled TITLE; STILL, given, is the URL of the picture
// shown until its program draws, or "" for a plain field; CARD the same until its page has painted;
// GROUND, the CSS background under either; ASKS, that its page asks for a graphics adapter
// itself; PROMPT, that a shell's prompt is what the page opens with; KEYBOARD, that no pointer opened it.
export function openWindow({ href, title, still, card, ground = "", asks, prompt, keyboard }, opener) {
  const url = new URL(href, document.baseURI);
  if (url.origin !== location.origin) throw new Error("a window holds a page of this site");
  const view = { opener, title, still, card, ground, asks, prompt, href: url.href, wide: innerWidth };
  show(view);
  const heading = element("span", { className: "title", textContent: title });
  view.size = button("", "", () => {
    put(view, view.side === "large" ? undefined : "large");
    view.frame.focus();
  }, "size");
  const way = "Ctrl+Shift+X leads to this bar";
  view.held = element("span", { className: "way", textContent: "Esc: mouse back", hidden: true });
  const header = element("header", { ondblclick: event => { if (event.target === heading) view.size.click(); } }, heading,
    ...keyboard ? [element("span", { className: "way", textContent: way })] : [], view.held,
    element("a", { href: url.href, target: "_blank", rel: "noopener", title: "In a tab of its own", ariaLabel: "In a tab of its own" }, sign("tab")),
    view.size, element("button", { type: "button", title: "Close", ariaLabel: "Close", className: "close", onclick: () => ask(view, () => close(view)) }, sign("close")));
  const edges = EDGES.map(edge => {
    const handle = element("i", {});
    handle.dataset.edge = edge;
    drag(view, handle, (box, dx, dy) => place(view, resized(edge, box, dx, dy)));
    return handle;
  });
  view.section = element("section", { className: "dolly-window", role: "dialog", ariaLabel: title, ariaDescription: way }, header, view.frame, ...edges);
  view.section.addEventListener("pointerdown", () => raise(view), { capture: true, passive: true });
  put(view);
  moveByBar(view, header);
  const width = Math.min(1100, innerWidth * 0.72), height = Math.min(760, innerHeight * 0.76), step = open.length % 6 * 34;
  place(view, { x: (innerWidth - width) / 2 - 60 + step, y: (innerHeight - height) / 3 + step, width, height });
  if (!open.length) visualViewport?.addEventListener("resize", viewport, { passive: true });
  viewport();
  open.push(view);
  if (!returning) matchSteps();
  document.body.append(view.section);
  conceal(view);
  raise(view);
  view.frame.focus();
  return view.section;
}

// A link within the page scrolls it and takes no step of the history, whose steps are the windows'.
document.addEventListener("click", event => {
  const link = event.target.closest?.('a[href^="#"]'), target = link?.hash && document.getElementById(link.hash.slice(1));
  if (!open.length || !target || event.defaultPrevented || event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
  event.preventDefault();
  target.scrollIntoView();
});
addEventListener("resize", () => {
  for (const view of open) {
    place(view, view.box);
    view.turned ||= innerWidth !== view.wide;
  }
}, { passive: true });
// The window of LINK, a card of the page; OPENER has the focus again once it is closed.
export function openFrom(link, keyboard, opener = link) {
  // The picture the link shows; an icon is none. Behind the front page's Dolly (front.mjs) none has loaded yet.
  const picture = link.querySelector("img"), shown = picture?.naturalWidth ? picture.currentSrc : opener === link ? "" : picture?.src ?? "";
  const cover = link.dataset.still !== undefined ? { still: shown } : picture?.width > 100 ? { card: shown } : {};
  return openWindow({ href: link.href, title: link.dataset.window || link.textContent.trim(), ...cover, ground: picture?.style.background,
    asks: link.dataset.needsWebgpu !== undefined, prompt: link.dataset.prompt !== undefined, keyboard }, opener);
}
document.addEventListener("click", event => {
  const link = event.target.closest?.("a[data-window]");
  // A page that cannot have shared memory leads to the image's own page, which says why.
  if (!link || event.defaultPrevented || event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey || !crossOriginIsolated) return;
  event.preventDefault();
  openFrom(link, event.detail === 0 || event.pointerType === "");
});
// The pictures further down come once the first screen is whole, so that a flick finds them there.
function fetchPictures() {
  for (const picture of document.querySelectorAll('img[loading="lazy"]')) Object.assign(picture, { fetchPriority: "low", loading: "eager" });
}
if (!navigator.connection?.saveData && !document.querySelector("iframe.computer")) {
  if (document.readyState === "complete") fetchPictures(); else addEventListener("load", fetchPictures, { once: true });
}
await isolated().catch(error => console.warn(error.message));
