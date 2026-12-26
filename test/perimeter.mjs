// The perimeter's request and sink ledger, shared by the tests that drive a hostile guest
// (perimeter-browser.mjs) and a hostile kernel (hostile-kernel-browser.mjs): two listeners on
// 127.0.0.1 (one answers 404 without CORS, one answers with CORS) as the ground truth of what
// leaves the page, every request of the browser context and, in Chromium, of DevTools, and every
// value written to a sink that loads or runs code, markup or a URL.
import assert from "node:assert/strict";
import { createServer } from "node:http";

export const marker = "PERIMETER-MARKER";

// Each request that arrives: its method and path, and the credentials the page could add.
async function listener(answer) {
  const arrived = [];
  const server = createServer((request, response) => {
    arrived.push({ line: `${request.method} ${request.url}`, cookie: request.headers.cookie, referer: request.headers.referer });
    answer(request, response);
  });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  return { arrived, origin: `http://127.0.0.1:${server.address().port}`,
    close: () => new Promise(resolve => { server.close(resolve); server.closeAllConnections(); }) };
}
export const silent = await listener((request, response) => response.writeHead(404).end());
export const answering = await listener((request, response) => request.url === "/curl/redirect"
  ? response.writeHead(302, { location: `${silent.origin}/curl/redirected`, "access-control-allow-origin": "*" }).end()
  : response.writeHead(200, { "access-control-allow-origin": "*", "content-type": "text/plain" })
    .end(`${marker} <a href="${silent.origin}/inbound">x</a>\n`));
export const listeners = [silent, answering];
export const closeListeners = () => Promise.all(listeners.map(listener => listener.close()));

// Runs before any script of the page: each write to a sink is kept as [sink, value].
function recordSinks() {
  const ledger = globalThis.__perimeter = { sinks: [], elements: [] };
  const record = (sink, value) => ledger.sinks.push([sink, String(value)]);
  for (const [type, property] of [[Element, "innerHTML"], [Element, "outerHTML"], [HTMLIFrameElement, "srcdoc"],
    [HTMLIFrameElement, "src"], [HTMLAnchorElement, "href"], [HTMLScriptElement, "src"], [HTMLImageElement, "src"],
    [HTMLLinkElement, "href"], [HTMLFormElement, "action"]]) {
    const descriptor = Object.getOwnPropertyDescriptor(type.prototype, property);
    Object.defineProperty(type.prototype, property, { ...descriptor, set(value) {
      record(`${type.name}.${property}`, value);
      return descriptor.set.call(this, value);
    } });
  }
  const methods = [[Element.prototype, "insertAdjacentHTML", ([, text]) => text], [Document.prototype, "write", values => values.join("")],
    [Document.prototype, "writeln", values => values.join("")], [window, "open", ([url]) => url],
    [URL, "createObjectURL", ([object]) => `blob of type ${object?.type}`],
    [Element.prototype, "setAttribute", ([name, value]) => /^(?:href|src|srcdoc|style|action|formaction|on.*)$/i.test(name) ? `${name}=${value}` : null]];
  for (const [owner, name, value] of methods) {
    owner[name] = new Proxy(owner[name], { apply(target, self, values) {
      const recorded = value(values);
      if (recorded !== null) record(name, recorded);
      return Reflect.apply(target, self, values);
    } });
  }
  // The harness calls eval itself (Playwright's waitForFunction): kept are the calls with a page file on the stack.
  const fromPage = () => new Error().stack.includes(`${location.origin}/`);
  for (const name of ["eval", "Function", "Worker", "SharedWorker"].filter(name => globalThis[name])) {
    globalThis[name] = new Proxy(globalThis[name], {
      apply(target, self, values) { if (fromPage()) record(name, values.join(",")); return Reflect.apply(target, self, values); },
      construct(target, values, newTarget) { if (fromPage()) record(name, values[0]); return Reflect.construct(target, values, newTarget); },
    });
  }
  new MutationObserver(records => {
    for (const node of records.flatMap(record => [...record.addedNodes])) {
      if (node.nodeType !== Node.ELEMENT_NODE) continue;
      for (const element of [node, ...node.querySelectorAll("*")]) {
        if (["a", "area", "iframe", "frame", "script", "link", "img", "form", "object", "embed", "base", "meta"].includes(element.localName)) {
          ledger.elements.push(`${element.localName} ${element.getAttribute("href") ?? element.getAttribute("src") ?? element.getAttribute("action") ?? ""}`);
        }
      }
    }
  }).observe(document, { childList: true, subtree: true });
}

// Chromium's own record of every request ("METHOD URL"), nested Workers included: a DevTools
// connection of the test's that attaches to every target and, recursively, to its children.
const devtoolsPort = await new Promise(resolve => {
  const probe = createServer().listen(0, "127.0.0.1", () => { const { port } = probe.address(); probe.close(() => resolve(port)); });
});
export const launch = { chromium: [`--remote-debugging-port=${devtoolsPort}`] };
export async function devtoolsRecorder() {
  const { webSocketDebuggerUrl } = await (await fetch(`http://127.0.0.1:${devtoolsPort}/json/version`)).json();
  const socket = new WebSocket(webSocketDebuggerUrl), requests = [];
  let id = 0;
  const send = (method, params, sessionId) => socket.send(JSON.stringify({ id: ++id, method, params, sessionId }));
  const attach = sessionId => send("Target.setAutoAttach", { autoAttach: true, waitForDebuggerOnStart: false, flatten: true }, sessionId);
  socket.addEventListener("message", ({ data }) => {
    const { method, params } = JSON.parse(data);
    if (method === "Target.attachedToTarget") { send("Network.enable", {}, params.sessionId); attach(params.sessionId); }
    // The browser's own windows (chrome://omnibox-popup) are no page's.
    if (method === "Network.requestWillBeSent" && !/^chrome:/.test(params.documentURL)) requests.push(`${params.request.method} ${params.request.url}`);
  });
  await new Promise(resolve => socket.addEventListener("open", resolve, { once: true }));
  attach();
  return { requests };
}

// Records PAGE's requests, responses and sink writes from before its first script.
export async function record(page) {
  const requests = [], statuses = new Map();
  page.context().on("request", request => requests.push(`${request.method()} ${request.url()}`));
  page.context().on("response", response => statuses.set(response.url(), response.status()));
  await page.addInitScript(recordSinks);
  return { requests, statuses };
}

// Forgets what the listeners and DevTools hold so far; the context's record keeps every request
// since the page loaded.
export function startLedger(devtools) {
  for (const listener of listeners) listener.arrived.length = 0;
  devtools?.requests.splice(0);
}

// Checks the ledger of PAGE since startLedger: requests reach the listeners only under the paths
// ALLOWED (any path where ALLOWED is true), never with the page's cookie or a referer; every other
// request is a file the page's own server serves; no sink takes a value with the marker, markup
// or a listener's origin, and every URL a sink or an added element takes is the page's, or in a link
// one of OFFERED, the addresses a guest gave href@0.
export async function checkLedger(label, page, origin, { requests, statuses }, { allowed = [], offered = [], devtools } = {}) {
  const ledger = await page.evaluate(() => globalThis.__perimeter);
  // The listeners are the ground truth; the context's record, and in Chromium its DevTools
  // record, must agree with them, by URL: a browser records a request it preflights, the
  // listener its OPTIONS.
  const atListeners = listeners.flatMap(listener => listener.arrived.map(({ line }) => `${listener.origin} ${line}`)).sort();
  const urls = lines => [...new Set(lines.map(line => line.replace(/ [A-Z]+ /, "")))].sort();
  const toListeners = lines => lines.flatMap(request => {
    const [method, url] = request.split(" "), target = new URL(url);
    return listeners.some(listener => listener.origin === target.origin) ? [`${target.origin} ${method} ${target.pathname}${target.search}`] : [];
  });
  assert.deepEqual(urls(toListeners(requests)), urls(atListeners), `${label}: the browser's record and the listeners' disagree`);
  if (devtools) assert.deepEqual(urls(toListeners(devtools.requests)), urls(atListeners), `${label}: DevTools' record and the listeners' disagree`);
  const admitted = path => allowed === true || allowed.some(prefix => path.startsWith(prefix));
  assert.deepEqual(atListeners.filter(line => !admitted(line.split(" ")[2])), [], `${label}: a request reached a listener`);
  assert.deepEqual(listeners.flatMap(listener => listener.arrived).filter(({ cookie, referer }) => cookie || referer), [],
    `${label}: a request carried the page's cookie or a referer`);
  // Every other request is a file the page's own server serves, its path not the guest's.
  const foreign = [...requests, ...devtools?.requests ?? []].filter(request => {
    const url = request.split(" ")[1];
    if (/^(?:blob|data):/.test(url)) return false;
    const target = new URL(url);
    if (listeners.some(listener => listener.origin === target.origin)) return !admitted(target.pathname);
    return target.origin !== origin || url.includes(marker) || statuses.get(url) === 404;
  });
  assert.deepEqual(foreign, [], `${label}: a request beyond the page's own files`);
  // No sink value carries the guest's marker or a listener; every URL a sink takes is the page's.
  const guestValue = value => value.includes(marker) || value.includes("<img src=x") ||
    listeners.some(listener => value.includes(listener.origin) || value.includes(listener.origin.slice(7)));
  assert.deepEqual(ledger.sinks.filter(([, value]) => guestValue(value)), [], `${label}: a sink took a guest value`);
  assert.deepEqual(ledger.sinks.filter(([sink]) => ["eval", "Function", "SharedWorker", "open", "write", "writeln"].includes(sink)), [], label);
  const pageUrl = value => /^(?:blob|data):|^about:blank$/.test(value) || new URL(value, origin).origin === origin;
  const urlSinks = ["HTMLIFrameElement.src", "HTMLAnchorElement.href", "HTMLScriptElement.src", "HTMLImageElement.src",
    "HTMLLinkElement.href", "HTMLFormElement.action", "Worker"];
  assert.deepEqual(ledger.sinks.filter(([sink, value]) => urlSinks.includes(sink) && !pageUrl(value) &&
    !(sink === "HTMLAnchorElement.href" && offered.includes(value))), [], label);
  assert.deepEqual(ledger.elements.filter(element => !offered.some(address => element === `a ${address}`)).filter(element => guestValue(element) || !pageUrl(element.split(" ")[1] || "about:blank")), [], label);
}
