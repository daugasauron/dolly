import { DOLLY_ERRNO as E, DOLLY_HTML_OPEN, DOLLY_HTML_ANSWER, DOLLY_HTML_CLOSE, DOLLY_HTML_DOCUMENT_MAX,
  DOLLY_HTML_FIELDS_MAX } from "./abi.mjs";
export { DOLLY_HTML_ABI_DIGEST as digest } from "./abi.mjs";

// After the user closes a popup, the next is refused for this long, so the
// user reaches the terminal (and Ctrl+C) before a program shows another.
const quietMilliseconds = 2000;

// The popup's look is the page's: an embedding sets these on boot()'s element
// (or above it) in its own style sheet; unset, they are Dolly's. The first
// three are the terminal's colours too (display@0). A font file,
// --dolly-html-font-file: url(…), is the font the first family names.
const themeProperties = Object.freeze({
  "--dolly-background": "#262626",
  "--dolly-color": "#e8e3d7",
  "--dolly-accent": "#f2d45c",
  "--dolly-html-font": "ui-monospace, monospace",
  "--dolly-html-color-scheme": "dark",
});

// The popup's document: a program's styles are left out, so this is all of it.
const popupStyle = `
  :root { color-scheme: var(--dolly-html-color-scheme); accent-color: var(--dolly-accent);
    --line: color-mix(in srgb, var(--dolly-color) 35%, var(--dolly-background));
    --panel: color-mix(in srgb, var(--dolly-color) 9%, var(--dolly-background));
    color: var(--dolly-color); background: var(--dolly-background); font: 16px/1.5 var(--dolly-html-font); }
  body { margin: 0; padding: 1.25rem 1.5rem; overflow-wrap: anywhere; }
  body > :first-child { margin-top: 0; }
  h1, h2, h3, h4, h5, h6 { margin: 1.4em 0 0.5em; color: var(--dolly-accent); font-size: 1rem; line-height: 1.3; }
  h1 { font-size: 1.5rem; } h2 { font-size: 1.25rem; } h3 { font-size: 1.1rem; }
  p, ul, ol, dl, pre, blockquote, table, fieldset, details, figure { margin: 0 0 1rem; }
  ul, ol { padding-left: 1.6rem; } dt { font-weight: bold; } dd { margin-left: 1.6rem; }
  table { border-collapse: collapse; } caption { padding-bottom: 0.4rem; text-align: left; }
  th, td { padding: 0.3rem 0.7rem; border: 1px solid var(--line); text-align: left; vertical-align: top; }
  th { background: var(--panel); }
  pre, code, kbd, samp { font-family: inherit; } pre { padding: 0.7rem 0.9rem; overflow: auto; background: var(--panel); }
  blockquote { margin-left: 0; padding-left: 1rem; border-left: 3px solid var(--line); }
  hr { border: 0; border-top: 1px solid var(--line); }
  mark { color: var(--dolly-background); background: var(--dolly-accent); }
  summary { cursor: pointer; }
  details { margin: 0; border-top: 1px solid var(--line); } details details { margin-left: 0.75rem; }
  details > summary { padding: 0.75rem 0; color: var(--dolly-accent); }
  /* A nav of buttons is a menu: a grid of buttons a finger can hit. */
  nav { display: grid; grid-template-columns: repeat(auto-fill, minmax(min(12rem, 100%), 1fr)); gap: 0.5rem; margin: 0 0 1rem; }
  nav > button { min-height: 2.75rem; margin: 0; text-align: left; }
  button small { display: block; opacity: 0.7; font-size: 0.85em; }
  fieldset { padding: 0.75rem 1rem; border: 1px solid var(--line); } legend { padding: 0 0.4rem; }
  label { display: inline-block; margin: 0.2rem 0; }
  input, select, textarea, button { margin: 0.2rem 0; padding: 0.3rem 0.5rem; color: inherit; background: var(--panel);
    border: 1px solid var(--line); border-radius: 0; font: inherit; }
  input[type=checkbox], input[type=radio], input[type=range], input[type=color] { padding: 0; }
  textarea { display: block; width: 100%; box-sizing: border-box; }
  button, input[type=submit], input[type=reset] { padding: 0.35rem 1.1rem; cursor: pointer; }
  button:not([type=reset]):not([type=button]), input[type=submit] { border-color: var(--dolly-accent); }
  :focus-visible { outline: 2px solid var(--dolly-accent); outline-offset: 1px; }
  :user-invalid { border-color: #e07a5f; }
`;

// A document that is one <img> whose address holds a PNG, src="data:image/png;base64,…", is a
// picture: its bytes, and no address, reach the browser's decoder once its header says what size
// they are, and the page draws it on a canvas of its own (one in the popup's frame, where no script
// runs, shows nothing). Resolves to null for any other document; throws what the program is told
// of a picture that cannot be shown, so it can make another.
const pictureSide = 4096;
async function decodePicture(body) {
  const image = body.firstElementChild;
  if (body.childElementCount !== 1 || image.localName !== "img" || body.textContent.trim()) return null;
  const encoded = /^data:image\/png;base64,([A-Za-z0-9+/=\s]*)$/.exec(image.getAttribute("src") ?? "")?.[1];
  if (encoded === undefined) return null;
  let bytes;
  try { bytes = Uint8Array.from(atob(encoded), character => character.charCodeAt(0)); } catch { throw new Error("the picture is not base64"); }
  // The signature and the first chunk, IHDR, whose first two words are the width and the height.
  const header = [0x89504e47, 0x0d0a1a0a, 13, 0x49484452], view = new DataView(bytes.buffer);
  if (bytes.length < 33 || header.some((word, index) => view.getUint32(4 * index) !== word)) throw new Error("the picture is not a PNG");
  const [width, height] = [view.getUint32(16), view.getUint32(20)];
  if (![width, height].every(side => side >= 1 && side <= pictureSide)) {
    throw new Error(`the picture is ${width} x ${height} pixels, a side has 1 to ${pictureSide}: make it smaller`);
  }
  const file = new Blob([bytes], { type: "image/png" }), alt = image.getAttribute("alt") ?? "";
  const bitmap = await createImageBitmap(file).catch(() => { throw new Error("the picture does not decode: write the PNG again"); });
  const canvas = Object.assign(document.createElement("canvas"), { width, height });
  canvas.setAttribute("role", "img");
  canvas.setAttribute("aria-label", alt);
  canvas.getContext("2d").drawImage(bitmap, 0, 0);
  bitmap.close();
  return { canvas, alt, file };
}

// The popup's frame: srcdoc, sandboxed without allow-scripts, so nothing runs in it,
// and of the page's origin (allow-same-origin), so the page builds it: the document's
// text and the elements and attributes below, copied into new elements of the frame's
// own. DOMParser parses the document, which loads and runs nothing there, and nothing
// else of it exists in the popup. A form's submit event reaches the page (allow-forms),
// which takes its fields and stops the submission. Without allow-popups,
// allow-top-navigation or allow-modals it opens nothing and navigates no other page.
// The frame has no script or style element, which the page's policy, which a srcdoc
// frame takes, could refuse.
const frameSandbox = "allow-same-origin allow-forms";
function build(frame, { body, theme, font }, answer) {
  const view = frame.contentWindow, page = frame.contentDocument;
  const shown = new Set(("h1 h2 h3 h4 h5 h6 p br hr div span section article header footer main aside nav " +
    "blockquote pre code kbd samp var em strong b i u s small mark sub sup abbr cite q dfn time data del ins " +
    "figure figcaption address ul ol li dl dt dd table caption colgroup col thead tbody tfoot tr th td " +
    "details summary form fieldset legend label input button select option optgroup textarea output progress meter")
    .split(" "));
  // Shown without the element: an unknown element's text stays, these go with theirs.
  const dropped = new Set("title script style template noscript iframe object embed video audio canvas datalist".split(" "));
  const attributes = {
    "*": ["id", "title", "lang", "dir"],
    ol: ["start", "reversed", "type"], li: ["value"], col: ["span"], colgroup: ["span"],
    th: ["colspan", "rowspan", "headers", "scope", "abbr"], td: ["colspan", "rowspan", "headers"],
    time: ["datetime"], data: ["value"], del: ["datetime"], ins: ["datetime"], details: ["open"],
    form: ["novalidate"], fieldset: ["name", "disabled"], label: ["for"], output: ["name", "for", "form"],
    input: ["type", "name", "value", "checked", "disabled", "readonly", "required", "min", "max", "step",
      "minlength", "maxlength", "placeholder", "size", "multiple", "inputmode", "form"],
    button: ["type", "name", "value", "disabled", "form"], select: ["name", "multiple", "required", "disabled", "size", "form"],
    option: ["value", "selected", "disabled", "label"], optgroup: ["label", "disabled"],
    textarea: ["name", "rows", "cols", "placeholder", "required", "readonly", "disabled", "minlength", "maxlength", "wrap", "form"],
    progress: ["value", "max"], meter: ["value", "min", "max", "low", "high", "optimum"],
  };
  // Controls of other types are left out: a password field would invite the
  // browser to fill one in, a file field to choose a file, an image button to load
  // an image, and a plain button does nothing without a script.
  const types = { input: new Set(("text search email url tel number range date month week time datetime-local " +
    "color checkbox radio hidden submit reset").split(" ")), button: new Set(["submit", "reset"]) };
  const autofilled = new Set(["input", "select", "textarea"]);
  const copy = (from, to) => {
    for (const node of from.childNodes) {
      if (node.nodeType === Node.TEXT_NODE) to.append(node.data);
      if (node.nodeType !== Node.ELEMENT_NODE || node.namespaceURI !== "http://www.w3.org/1999/xhtml" ||
          dropped.has(node.localName)) continue;
      if (node.localName === "img") { to.append(node.getAttribute("alt") ?? ""); continue; }
      if (!shown.has(node.localName)) { copy(node, to); continue; }
      const type = node.getAttribute("type")?.toLowerCase();
      if (types[node.localName] && type !== undefined && !types[node.localName].has(type)) continue;
      const element = page.createElement(node.localName);
      for (const name of [...attributes["*"], ...attributes[node.localName] ?? []]) {
        if (node.hasAttribute(name)) element.setAttribute(name, node.getAttribute(name));
      }
      // The browser offers none of the user's saved addresses, cards or past entries: one chosen
      // would fill every field of the program's form, seen or not. Chrome offers a saved address
      // under "off" and none under a token it does not know; a control's unknown token defers to
      // its form's "off", which Firefox takes (measured).
      if (node.localName === "form") element.setAttribute("autocomplete", "off");
      else if (autofilled.has(node.localName)) element.setAttribute("autocomplete", "dolly-program-field");
      copy(node, element);
      to.append(element);
    }
  };
  const look = new view.CSSStyleSheet();
  look.replaceSync(popupStyle);
  page.adoptedStyleSheets = [look];
  for (const [name, value] of Object.entries(theme)) page.documentElement.style.setProperty(name, value);
  if (font) page.fonts.add(new view.FontFace(theme["--dolly-html-font"].split(",")[0].trim().replace(/^(["'])(.*)\1$/, "$2"), font));
  copy(body, page.body);
  page.addEventListener("submit", event => {
    event.preventDefault();
    const fields = String(new URLSearchParams(new view.FormData(event.target, event.submitter)));
    if (fields.length <= DOLLY_HTML_FIELDS_MAX) answer(fields);
    else answer.tooLarge();
  });
  page.addEventListener("keydown", event => { if (event.key === "Escape") answer(null); });
  // A file let go here would open in place of the form; a field still takes text.
  for (const type of ["dragover", "drop"]) page.addEventListener(type, event => {
    if (!event.dataTransfer?.types.includes("Files") && event.target.matches?.("input, textarea")) return;
    event.preventDefault();
    if (event.dataTransfer) event.dataTransfer.dropEffect = "none";
  });
  page.querySelector("input:not([type=hidden]), select, textarea, button")?.focus();
}

const pageStyle = `
  #html-popup { position: absolute; inset: 0; z-index: 8; display: flex; align-items: center; justify-content: center;
    padding: 1rem; background: rgb(0 0 0 / 0.55); }
  #html-popup > div { display: flex; flex-direction: column; width: min(56rem, 100%); height: 100%; max-height: 48rem;
    border: 1px solid var(--dolly-ui-accent); }
  #html-popup .html-popup-buttons { display: flex; justify-content: flex-end; }
  #html-popup button { margin: 0.4rem; }
  #html-popup iframe { flex: 1; width: 100%; border: 0; }
  #html-popup canvas { flex: 1; min-height: 0; margin: 0.6rem; object-fit: contain; }
  #html-popup .html-popup-caption { margin: 0.3rem 0.6rem 0; font-size: 0.8rem; }
  #html-popup .html-popup-notice { margin: 0 0.6rem 0.3rem; color: var(--dolly-ui-alert); }
`;

// The embedding's font file, fetched once by the page: the popup fetches nothing.
const fontFiles = new Map();
function fontFile(style) {
  const location = /^url\(\s*(["']?)(.+)\1\s*\)$/.exec(style.getPropertyValue("--dolly-html-font-file").trim())?.[2];
  if (!location) return null;
  const url = new URL(location, document.baseURI).href;
  if (!fontFiles.has(url)) fontFiles.set(url, fetch(url).then(response => response.ok ? response.arrayBuffer() : null).catch(() => null));
  return fontFiles.get(url);
}

// The page shows one popup in boot()'s element, over the terminal, until the
// user submits a form of it or closes it (its Close button, or Escape), or
// the program withdraws it. A document that is one picture leaves the keys,
// Escape with them, to the program in the terminal, and the page of an
// embedding may take it instead: the event "dolly-picture" on boot()'s
// element, whose detail is { canvas, alt, save(), close() }. A listener that
// calls preventDefault() shows the canvas where it likes, and no popup opens;
// close() is for its own Close button, and keeps the next popup away as Close does.
export function browser({ mount, keyboard, send }) {
  // An adopted style sheet, which a page's style-src without 'unsafe-inline' allows.
  const look = new CSSStyleSheet();
  look.replaceSync(pageStyle);
  document.adoptedStyleSheets = [...document.adoptedStyleSheets, look];
  let shown = null, quietUntil = 0, pressing = false, saved = 0;
  // A program that withdraws its popup as fast as it shows the next takes the Close button
  // from under the finger: a press on it is the user's Close, whatever became of the popup since.
  const quiet = () => {
    quietUntil = performance.now() + quietMilliseconds;
    send({ type: "html-quiet" });
  };
  // The keyboard goes back to the terminal from the popup, never from a control of the embedding's page.
  function remove() {
    const focused = document.activeElement;
    const held = shown?.element && (focused === document.body || shown.element.contains(focused));
    shown?.element?.remove();
    shown = null;
    if (held) keyboard?.focus({ preventScroll: true });
  }
  function withdraw() {
    if (pressing) quiet();
    remove();
  }
  function answer(fields) {
    if (fields === null) quietUntil = performance.now() + quietMilliseconds;
    send({ type: "html-answer", popup: shown.popup, fields });
    remove();
  }
  // The file's name is the page's, and the file the browser's to keep: a click saves it, as download@0's does.
  const saver = file => () => {
    const link = document.createElement("a"), url = URL.createObjectURL(file);
    link.href = url; link.download = `picture-${++saved}.png`;
    link.click();
    setTimeout(() => URL.revokeObjectURL(url), 60_000);
  };
  const button = (textContent, action) => {
    const element = Object.assign(document.createElement("button"), { type: "button", textContent });
    element.addEventListener("click", action);
    return element;
  };
  // One picture is decoded at a time, however fast a program replaces its popup.
  let decoding = Promise.resolve();
  async function prepare(popup, source) {
    if (shown?.popup !== popup) return null;
    const { body } = new DOMParser().parseFromString(source, "text/html");
    try { return { body, picture: await decodePicture(body) }; }
    catch ({ message }) { return { refused: message }; }
  }
  const released = () => { pressing = false; };
  for (const type of ["pointerup", "pointercancel"]) addEventListener(type, released, true);
  return {
    messages: {
      async "html-show"({ popup, document: source }) {
        if (!Number.isSafeInteger(popup) || typeof source !== "string") throw new Error("Dolly supplied an invalid popup");
        if (shown) withdraw();
        // The program may withdraw the popup while its picture is decoded and the font is fetched.
        shown = { popup };
        // Sent before the Worker knew that the user closed the last one.
        if (performance.now() < quietUntil) return answer(null);
        const style = getComputedStyle(mount);
        const theme = Object.fromEntries(Object.entries(themeProperties)
          .map(([name, fallback]) => [name, style.getPropertyValue(name).trim() || fallback]));
        const prepared = await (decoding = decoding.then(() => prepare(popup, source)));
        if (!prepared) return;
        const { body, picture, refused } = prepared, font = await fontFile(style);
        if (shown?.popup !== popup) return;
        if (refused) return answer(String(new URLSearchParams({ refused })));
        const save = picture && saver(picture.file);
        if (picture) {
          const detail = { canvas: picture.canvas, alt: picture.alt, save, close: quiet };
          if (!mount.dispatchEvent(new CustomEvent("dolly-picture", { cancelable: true, detail }))) return answer("");
        }
        const element = document.createElement("div"), box = document.createElement("div");
        const close = button("Close", () => answer(null));
        close.addEventListener("pointerdown", () => { pressing = true; });
        const buttons = Object.assign(document.createElement("div"), { className: "html-popup-buttons" });
        // The next space or Enter is the terminal's, and saves nothing again.
        if (picture) buttons.append(button("Save picture", () => { save(); keyboard?.focus({ preventScroll: true }); }));
        buttons.append(close);
        // What the page says itself, outside the program's frame: whose page it is, and
        // why an answer did not go.
        const words = `A ${picture ? "picture" : "page"} a program in Dolly shows`;
        const caption = Object.assign(document.createElement("p"), { className: "html-popup-caption", textContent: words });
        element.id = "html-popup";
        box.className = "dolly-ui";
        element.setAttribute("role", "dialog");
        element.setAttribute("aria-label", words);
        element.append(box);
        shown = { popup, element, picture };
        if (picture) {
          box.append(caption, buttons, picture.canvas);
          return mount.append(element);
        }
        const notice = Object.assign(document.createElement("p"), { className: "html-popup-notice", hidden: true });
        notice.setAttribute("role", "alert");
        const frame = Object.assign(document.createElement("iframe"), { title: words });
        frame.setAttribute("sandbox", frameSandbox);
        frame.srcdoc = "<!doctype html>";
        const reply = Object.assign(fields => answer(fields), { tooLarge() {
          notice.textContent = `This answer is over ${DOLLY_HTML_FIELDS_MAX / 1024} KiB, more than a program takes: shorten it.`;
          notice.hidden = false;
        } });
        frame.addEventListener("load", () => { if (shown?.element === element) build(frame, { body, theme, font }, reply); }, { once: true });
        element.addEventListener("keydown", event => { if (event.key === "Escape") answer(null); });
        box.append(caption, buttons, notice, frame);
        mount.append(element);
        frame.focus();
      },
      "html-close"({ popup }) { if (shown?.popup === popup) withdraw(); },
    },
    // The popup's keys are its own; Ctrl+C there still interrupts the program. A picture's buttons
    // take the keys that press and pass them, and every other key is the terminal's.
    claimsKey: event => !shown?.element?.contains(event.target) ? false
      : !shown.picture ? "interrupt" : ["Enter", " ", "Tab"].includes(event.key) && "key",
    dispose() {
      shown?.element?.remove();
      shown = null;
      for (const type of ["pointerup", "pointercancel"]) removeEventListener(type, released, true);
      document.adoptedStyleSheets = document.adoptedStyleSheets.filter(sheet => sheet !== look);
    },
  };
}

// The Worker holds the popup shown and what the user did with it, which the
// kernel's ANSWER takes once.
export function worker({ send, get }) {
  const decode = new TextDecoder("utf-8", { fatal: true, ignoreBOM: true });
  const encode = new TextEncoder();
  let shown = null, popups = 0, quietUntil = 0;
  return {
    messages: {
      "html-quiet"() { quietUntil = performance.now() + quietMilliseconds; },
      "html-answer"({ popup, fields }) {
        if (shown?.popup !== popup || "fields" in shown || fields !== null && typeof fields !== "string") return;
        shown.fields = fields;
        if (fields === null) quietUntil = performance.now() + quietMilliseconds;
        get("runtime").serviceDeferred();
      },
    },
    bindings: { "env.dolly_html_dispatch": (operation, address, length) => {
      const memory = get("runtime").memory.buffer;
      const [start, size] = [address, length].map(Number);
      if (![start, size].every(Number.isSafeInteger) || start < 0 || size < 0 ||
          start > memory.byteLength - size) return -E.EINVAL;
      if (operation === DOLLY_HTML_OPEN) {
        if (size < 1 || size > DOLLY_HTML_DOCUMENT_MAX) return -E.EINVAL;
        if (shown) return -E.EBUSY;
        if (performance.now() < quietUntil) return -E.ECANCELED;
        let document;
        try { document = decode.decode(new Uint8Array(memory, start, size).slice()); }
        catch { return -E.EILSEQ; }
        shown = { popup: ++popups };
        send({ type: "html-show", popup: shown.popup, document });
        return 0;
      }
      if (!shown) return -E.EBADF;
      if (operation === DOLLY_HTML_ANSWER) {
        if (!("fields" in shown)) return -E.EAGAIN;
        const { fields } = shown;
        shown = null;
        if (fields === null) return -E.ECANCELED;
        const bytes = encode.encode(fields);
        if (bytes.length > Math.min(size, DOLLY_HTML_FIELDS_MAX)) return -E.EMSGSIZE;
        new Uint8Array(memory, start, bytes.length).set(bytes);
        return bytes.length;
      }
      if (operation !== DOLLY_HTML_CLOSE || size !== 0) return -E.EINVAL;
      send({ type: "html-close", popup: shown.popup });
      shown = null;
      return 0;
    } },
  };
}
