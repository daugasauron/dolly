import { buildLog } from "./build-log.mjs";
import { question } from "./question.mjs";
import { holdIndicators, indicatorCorner, showIndicators } from "./page-indicators.mjs";
import { hostRegistry } from "../host/modules.mjs";
import { hostRequirement } from "../host/requirements.mjs";
import { pageChords } from "./page-chords.mjs";
import { terminalText } from "./terminal-text.mjs";
import { imageBase, imageDefinition, loadImages } from "./images.mjs";
import { pageNetwork, serveNetworkFetches } from "./network.mjs";
import * as processConstants from "./process-constants.mjs";

// The terminal's own look: its canvas, the hidden keyboard, the boot log, and
// the notes in its corners (the status line and the indicators), which lie in
// boot()'s element and style nothing else of the page. A host module brings the
// look of what else it adds; the page, the boot log's font (the site's is
// Iosevka, dist/IosevkaTerm-SemiBold.woff2).
const pageStyle = new CSSStyleSheet();
pageStyle.replaceSync(`
  .dolly-terminal { position: relative; overflow: hidden; outline: none; caret-color: transparent;
    /* One box for the frame, which the display's canvas and gpu@0's share, above input@0's bar. */
    display: grid; grid-template: minmax(0, 1fr) auto / minmax(0, 1fr);
    /* Dolly's own UI in the embedding's colours (docs/embedding.md), unset Dolly's: the three, the
       terminal's bright black for what is quieter, and mixes of them for raised and sunken parts. */
    --dolly-ui-background: var(--dolly-background, #262626); --dolly-ui-color: var(--dolly-color, #e8e3d7);
    --dolly-ui-accent: var(--dolly-accent, #f2d45c); --dolly-ui-quiet: var(--dolly-display-palette-8, #77736c);
    --dolly-ui-raised: color-mix(in srgb, var(--dolly-ui-color) 7%, var(--dolly-ui-background));
    --dolly-ui-sunken: color-mix(in srgb, var(--dolly-ui-background) 66%, black);
    --dolly-ui-alert: #e98773; }
  .dolly-terminal #display { grid-area: 1 / 1; width: 100%; height: 100%; cursor: text; touch-action: none;
    object-fit: contain; transform: var(--dolly-frame-view, none); transform-origin: 0 0; }
  .dolly-terminal #keyboard { position: fixed; left: -10000px; top: 0; width: 1px; height: 1px; opacity: 0; caret-color: transparent; }
  .dolly-terminal #bootstrap-log { position: absolute; inset: 0; z-index: 1; margin: 0; padding: 1rem 1.15rem; overflow: auto;
    white-space: pre-wrap; color: var(--dolly-ui-color); background: var(--dolly-ui-background);
    font: 600 20px/1.35 "Dolly IosevkaTerm SemiBold", monospace;
    scrollbar-width: thin; scrollbar-color: var(--dolly-ui-accent) var(--dolly-ui-background); }
  .dolly-terminal #bootstrap-log[hidden] { display: none; }
  /* The page's notes over the display, the status line and the indicators (page-indicators.mjs): a column
     a corner, each note in the embedding's colours and its popups' font (docs/embedding.md) with a border
     of its state's colour (quiet, accent, alert). Only their links and buttons take the pointer. */
  /* In the frame's cell: a note at the bottom stays above input@0's bar, whose buttons it would cover. */
  .dolly-terminal .page-corner { grid-area: 1 / 1 / 2 / 2; position: absolute; z-index: 7; display: flex; flex-direction: column; gap: 0.35rem;
    max-width: calc(100% - 1rem); pointer-events: none; }
  .dolly-terminal .page-corner[data-corner^="top"] { top: 0.5rem; }
  .dolly-terminal .page-corner[data-corner^="bottom"] { bottom: 0.5rem; }
  .dolly-terminal .page-corner[data-corner$="left"] { left: 0.5rem; align-items: flex-start; }
  .dolly-terminal .page-corner[data-corner$="right"] { right: 0.5rem; align-items: flex-end; }
  .dolly-terminal .page-corner > * { box-sizing: border-box; max-width: 100%; margin: 0; padding: 0.2rem 0.45rem;
    color: var(--dolly-ui-color); background: var(--dolly-ui-background); border: 1px solid var(--dolly-ui-quiet);
    font: 13px/1.5 var(--dolly-html-font, ui-monospace, monospace); list-style: none; overflow-wrap: anywhere; }
  .dolly-terminal .page-corner > [hidden], html[data-indicators="hidden"] .page-indicator,
  html:not([data-indicators="asked"]) :is(.page-indicator[data-put-away], .indicator-details) { display: none; }
  /* The word for a graphics card goes after three seconds, also while other notes stay. */
  html[data-indicators="shown"] #gpu-status[data-gpu="hardware"] { animation: indicator-brief 3s step-end forwards; }
  @keyframes indicator-brief { to { visibility: hidden; } }
  .dolly-terminal .page-corner li { display: flex; gap: 0.45rem; align-items: baseline; }
  .dolly-terminal .page-corner li + li { margin-top: 0.25rem; }
  .dolly-terminal .page-corner li > span { flex: 1; }
  .dolly-terminal .page-corner a { color: var(--dolly-ui-accent); pointer-events: auto; }
  .dolly-terminal .page-corner button { cursor: pointer; pointer-events: auto; }
  .dolly-terminal .page-corner > * button { padding: 0 0.4rem; color: inherit; background: var(--dolly-ui-raised);
    border: 1px solid var(--dolly-ui-quiet); font: inherit; }
  .dolly-terminal #gpu-status button { min-width: 44px; min-height: 44px; margin-left: 0.6rem; font-size: 20px; vertical-align: middle; }
  @media (max-width: 640px) { .dolly-terminal #bootstrap-log { padding: 0.65rem 0.75rem; } }
`);

function element(tag, properties, attributes = {}) {
  const node = Object.assign(document.createElement(tag), properties);
  for (const [name, value] of Object.entries(attributes)) node.setAttribute(name, value);
  return node;
}

// Runs an image in `mount`, an element the embedding sizes, from the image
// directory `images` (images.mjs). The embedding, trusted page code, names the
// host modules the page has (`modules`, the URLs of their manifests) and sets
// the page's HTTP policy (`http`: { policy, relays }, network.mjs), both
// before anything of the guest runs. `files` ({ "/absolute/path": string or Uint8Array }) are
// written over the restored image before its ENTRY starts. `site`, given, is the
// root of the routes a module may link to (session/, sessions/, docs/). `links`
// ({ NAME: { href, text } }) are the links out of the page that href@0 offers by name. It
// resolves to the page's API (window.__dolly on the site) once the image's ENTRY runs.
export function boot(mount, { images, image, modules, site, http = {}, files = {}, session, recover, memory, links } = {}) {
  return run(mount, { images, modules, site, http, memory, links }, async registry => {
    // A saved session restores its image as it was saved, as the module that
    // keeps sessions selects it: files are for a fresh start, which `recover` is,
    // with the save's files in a directory of their own.
    const saved = session ?? recover, recovering = session === undefined && recover !== undefined;
    const selected = saved === undefined ? null : await registry.selectBoot({ image, loadSession: true, session: saved, recovering });
    if (saved !== undefined && !selected) throw new Error("no host module of this page opens a saved session");
    const definition = imageDefinition(selected?.image ?? image);
    if (!definition || typeof files !== "object" || files === null) throw new Error("invalid Dolly boot options");
    if (definition.entry === null) throw new Error(`${image} has no ENTRY; it only builds`);
    const given = [];
    for (const value of definition.hostRequirements) if (registry.has(value) || !await switchesOthers(value)) given.push(value);
    return { image: definition.image, label: selected?.label ?? "PRECOMPILED SYSTEM", configuration: selected?.configuration,
      declared: definition.httpPolicy,
      required: [...new Set([...given, ...selected ? [selected.module] : []])],
      start: () => ({ message: { files: selected && !recovering ? {} : files }, transfers: [] }) };
  });
}

// A module that switches others (its manifest's `switches`: nena@0) is the
// embedding's to give: where boot()'s modules leave it out, an image that
// declares it runs without switching modules (docs/embedding.md). Only the
// runtime's own modules can be one, so its manifest lies beside this file.
async function switchesOthers(value) {
  const url = new URL(`../host/${hostRequirement(value).name}/module.json`, import.meta.url).href;
  return import(url, { with: { type: "json" } }).then(({ default: manifest }) => manifest.switches === true, () => false);
}

// What boot() does, for the routes of the site too (site.mjs), which build and
// restore images of their own and give the host modules the site's
// `imageBuilder` (host/README.md); an image's route gives the catalog records
// its session reads (`records`, images.mjs). `route(registry)` selects what runs:
// - image, label: the route's image ("custom" for none) and its boot log line;
// - required, enabled: the host modules the image requires, and those the page
//   enables (by default the required ones), which a build alone may set;
// - configuration, inherited: the modules' configuration, and what the page's
//   network inherits from the tab that opened this one (network.mjs);
// - declared: the HTTP policy the image's recipe declares, which narrows the
//   page's network (network.mjs), or null;
// - worker: the runtime Worker's URL, by default dist/dolly-runtime-worker.mjs (runtime-worker.mjs bundled);
// - start(host, report, network): before the Worker starts, the fields it adds
//   to the configure message ({ message, transfers }), or null once an image
//   without ENTRY is built;
// - message(message): each message of the Worker;
// - running(host, network): the context host modules' entryStarted is given
//   beside `image`, and members of the page's handle.
export async function run(mount, { images, records, modules, site, http, imageBuilder, memory, links }, route) {
  // Adopted once, which a page's style-src without 'unsafe-inline' allows.
  if (!document.adoptedStyleSheets.includes(pageStyle)) document.adoptedStyleSheets = [...document.adoptedStyleSheets, pageStyle];
  const canvas = element("canvas", { id: "display", hidden: true }, { "aria-label": "Dolly sandbox framebuffer" });
  const keyboard = element("textarea", { id: "keyboard" }, { "aria-label": "Dolly keyboard input",
    autocomplete: "off", autocapitalize: "off", spellcheck: "false" });
  const bootstrapLog = element("pre", { id: "bootstrap-log" }, { "aria-live": "polite" });
  const status = element("div", { id: "session-status", hidden: true }, { role: "status" });
  mount.classList.add("dolly-terminal");
  mount.replaceChildren(canvas, keyboard, bootstrapLog);
  indicatorCorner(mount, "top-right").append(status);
  const bootstrapOutput = buildLog(bootstrapLog);
  const appendBootstrap = text => bootstrapOutput.append(text);
  pageChords(mount, keyboard);
  const bootstrapDecoder = new TextDecoder();

  let runtimeWorker;
  let host;
  let rejectReady = null;
  let runtimeReady = false;
  let statusTimer;

  // The runtime stopped: its host modules let go of the page, and the bootstrap
  // log shows the reason over whatever a module drew.
  function fatal(message) {
    rejectReady?.(new Error(message));
    host?.dispose();
    runtimeWorker?.terminate();
    bootstrapLog.hidden = false;
    appendBootstrap(`\nFATAL\n${message}\n`);
    document.documentElement.dataset.dollyStatus = "failed";
  }

  // The image is over when its ENTRY process is. The page says how in its own
  // text below the display, which keeps the last frame and gives up that strip:
  // a program can draw a lookalike while it runs, but nothing of the guest can
  // cover, change or remove this notice. A module may offer a link beside
  // "start again".
  function ended({ status: code, signal, failure }) {
    const offers = host.ended();
    host.dispose();
    runtimeWorker.terminate();
    const signalName = Object.keys(processConstants).find(name =>
      /^DOLLY_PROCESS_SIG(?!NAL)/.test(name) && processConstants[name] === signal)?.slice("DOLLY_PROCESS_".length);
    const how = failure ? `failed: ${failure}` : signal ? `was ended by ${signalName ?? `signal ${signal}`}`
      : `exited with status ${code}`;
    const notice = mount.appendChild(element("div", { id: "image-ended" }, { role: "alert" }));
    notice.style.cssText = "position:absolute;left:0;right:0;bottom:0;z-index:9;padding:0.6rem 1rem;" +
      "color:var(--dolly-ui-color);background:var(--dolly-ui-background);border-top:1px solid var(--dolly-ui-accent);font-size:16px";
    const links = [{ text: "Reload to start again", href: location.href }, ...offers].map(({ text, href }) =>
      Object.assign(document.createElement("a"), { textContent: text, href, style: "color:var(--dolly-ui-accent);margin-left:1.5ch" }));
    notice.append(`This image has ended: its program ${how}.`, ...links);
    // The notice takes the element's bottom strip; the last frame and the log keep the rest.
    Object.assign(canvas.style, { height: `calc(100% - ${notice.offsetHeight}px)`, objectFit: "contain",
      objectPosition: "left top" });
    bootstrapLog.style.bottom = `${notice.offsetHeight}px`;
    links[0].focus();
    document.documentElement.dataset.dollyStatus = "exited";
  }

  function showStatus(message, persistent = false) {
    clearTimeout(statusTimer);
    status.textContent = message;
    status.hidden = false;
    if (!persistent) statusTimer = setTimeout(() => { status.hidden = true; }, 6000);
  }

  addEventListener("pagehide", () => { host?.dispose(); runtimeWorker?.terminate(); });
  try {
    document.documentElement.dataset.dollyStatus = "loading";
    await loadImages(images, undefined, records);
    if (!Array.isArray(modules) || !modules.length || !(site === undefined || typeof site === "string")) {
      throw new Error("invalid Dolly boot options");
    }
    const registry = await hostRegistry(modules);
    const selected = await route(registry);
    const { image } = selected;
    // The Worker loads its code while the page starts the host modules; it waits for configure.
    runtimeWorker = new Worker(selected.worker ?? new URL("../dist/dolly-runtime-worker.mjs", import.meta.url), {
      type: "module",
      name: "dolly-runtime",
    });
    // An uncaught failure in the Worker, a kernel trap outside a system call
    // among them, is the runtime's end: the page says so.
    runtimeWorker.addEventListener("error", event => {
      const message = event.message || "the runtime Worker failed";
      if (rejectReady) rejectReady(new Error(message)); else fatal(message);
    });
    // Prepared, it fetches the kernel too: a page that lacks a module the image requires fails
    // before that download.
    if (selected.required.every(value => registry.has(value))) {
      runtimeWorker.postMessage({ type: "prepare", images: imageBase.href, records, modules: registry.urls,
        hostModules: selected.enabled ?? selected.required });
    }
    appendBootstrap(`DOLLY / ${image.toUpperCase()} / ${selected.label}\n\n`);
    const network = pageNetwork({ embedding: http, inherited: selected.inherited, declared: selected.declared, applicationBase: imageBase, mount, keyboard });
    serveNetworkFetches(network, runtimeWorker);
    host = await registry.createHost("browser", selected.enabled ?? selected.required, {
      send: (message, transfers = []) => runtimeWorker.postMessage(message, transfers),
      resources: { mount, canvas, keyboard, applicationBase: imageBase, site: site && new URL(site), imageBuilder, imageDefinition, memory, links,
        network, claimsKey: network.claimsKey, showStatus, fatal, question: (...values) => question({ mount, keyboard }, ...values),
        indicators: { hold: holdIndicators, show: showIndicators, corner: name => indicatorCorner(mount, name) } },
      configuration: selected.configuration,
    });
    host.require(selected.required);
    const started = selected.start ? await selected.start(host, appendBootstrap, network) : { message: {}, transfers: [] };
    if (started === null) {
      document.documentElement.dataset.dollyStatus = "built";
      host.dispose();
      runtimeWorker.terminate();
      return null;
    }

    runtimeWorker.addEventListener("message", (event) => {
      const message = event.data;
      void host.handle(message).catch(error => fatal(error.message));
      selected.message?.(message);
      if (message.type === "bootstrap") {
        appendBootstrap(message.text);
      } else if (message.type === "bootstrap-bytes") {
        appendBootstrap(bootstrapDecoder.decode(message.bytes, { stream: true }));
      } else if (message.type === "exited") {
        ended(message);
      } else if (message.type === "error" && runtimeReady) {
        fatal(message.stack ? `${message.message}\n${message.stack}` : message.message);
      }
    });
    runtimeWorker.postMessage({
      type: "configure",
      image,
      images: imageBase.href,
      records,
      modules: registry.urls,
      hostModules: host.enabled,
      hostConfiguration: host.configuration,
      required: selected.required,
      ...started.message,
    }, [...host.transfers, ...started.transfers]);

    const ready = await new Promise((resolve, reject) => {
      rejectReady = reject;
      runtimeWorker.addEventListener("message", function onMessage(event) {
        if (event.data.type === "ready") {
          runtimeWorker.removeEventListener("message", onMessage);
          resolve(event.data);
        } else if (event.data.type === "error") {
          runtimeWorker.removeEventListener("message", onMessage);
          const error = new Error(event.data.message);
          if (event.data.stack) error.stack = event.data.stack;
          reject(error);
        }
      });
    }).finally(() => { rejectReady = null; });
    appendBootstrap(bootstrapDecoder.decode());
    runtimeReady = true;
    document.documentElement.dataset.image = ready.image;
    const { context, page } = await selected.running?.(host, network) ?? {};
    await host.entryStarted({ image, ...context });
    runtimeWorker.postMessage({ type: "entry-ready-ack" });
    // A module that shows the canvas replaces the bootstrap log.
    bootstrapLog.hidden = !canvas.hidden;

    keyboard.focus({ preventScroll: true });
    document.documentElement.dataset.dollyStatus = "ready";
    showIndicators();

    return Object.create(host.page, {
      ...Object.getOwnPropertyDescriptors({ ...terminalText(host.page), get hostModules() { return host.enabled; } }),
      ...Object.getOwnPropertyDescriptors(page ?? {}),
    });
  } catch (error) {
    runtimeReady = false;
    fatal(error instanceof Error ? error.message : String(error));
    throw error;
  }
}
