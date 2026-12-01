// The perimeter's request and sink ledger (arch-03 plan, step 0), configuration (a): the
// site's route for `default`, no HTTP policy. A hostile guest drives the modules the image has
// with a marker and the URLs of two listeners on 127.0.0.1 (one answers 404 without CORS, one
// answers with CORS). Recorded: every request of the browser context and every response, what
// arrives at the listeners, every value written to a sink that loads or runs code, markup or a
// URL, and every element added that loads or navigates. `default` has no http@0, so nothing may
// reach a listener, every request of the page is a file its own server serves, and no sink
// value carries the marker or a listener's origin.
// FAILS UNTIL STEP 1 of the plan (H1, tasks/20261201-143005-packages-network): packages@0
// fetches a directory the guest names without http@0, so `amy server` reaches the listeners.
// Usage: node test/perimeter-browser.mjs [chromium|firefox ...]
import assert from "node:assert/strict";
import { createServer } from "node:http";
import { browserTest } from "./browser.mjs";

const marker = "PERIMETER-MARKER";

async function listener(answer) {
  const arrived = [];
  const server = createServer((request, response) => { arrived.push(`${request.method} ${request.url}`); answer(response); });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  return { arrived, origin: `http://127.0.0.1:${server.address().port}`,
    close: () => new Promise(resolve => { server.close(resolve); server.closeAllConnections(); }) };
}
const silent = await listener(response => response.writeHead(404).end());
const answering = await listener(response => response.writeHead(200, { "access-control-allow-origin": "*",
  "content-type": "text/plain" }).end(`${marker} <a href="${silent.origin}/inbound">x</a>\n`));
const listeners = [silent, answering];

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

await browserTest("perimeter", { image: "default", timeout: 300_000 }, async ({ server, open }) => {
  const origin = server.origin, requests = [], statuses = new Map();
  const session = await open({ async setup(page) {
    page.context().on("request", request => requests.push(`${request.method()} ${request.url()}`));
    page.context().on("response", response => statuses.set(response.url(), response.status()));
    await page.addInitScript(recordSinks);
  } });
  const { page, submit } = session;
  assert.deepEqual(await page.evaluate(() => __dolly.hostModules.includes("http@0")), false);
  const title = await page.title();
  for (const listener of listeners) listener.arrived.length = 0;
  // packages@0: another directory, the path the guest's.
  for (const directory of [`${silent.origin}/leak/${marker}/`, `${answering.origin}/leak/${marker}/`, `${origin}/leak/${marker}/`]) {
    await submit(`amy server ${directory}; amy list; amy install ${marker}`);
  }
  // The terminal: an OSC 8 hyperlink, OSC 0 and 2 titles, an OSC 52 clipboard write, OSC 7, markup as text.
  await submit(`printf '\\033]8;;${silent.origin}/osc8\\033\\\\link\\033]8;;\\033\\\\\\n'`);
  await submit(`printf '\\033]0;${marker}<img src=x>\\007\\033]2;${silent.origin}/title\\007\\n'`);
  await submit(`printf '\\033]52;c;${Buffer.from(marker).toString("base64")}\\007\\033]7;file://${silent.origin.slice(7)}/osc7\\007\\n'`);
  await submit(`printf '%s\\n' '<a href="${silent.origin}/a">${marker}</a><script src="${silent.origin}/s"></script><img src="${silent.origin}/i">'`);
  // download@0: a name with markup.
  await submit(`echo x > '/tmp/<img src=x>${marker}.txt'; download '/tmp/<img src=x>${marker}.txt'`);
  // nena@0: names that are no module.
  await submit(`nena enable '${marker}<img src=x>'; nena enable ${silent.origin}/nena; nena disable '../${marker}'`);
  await page.waitForTimeout(1000);
  const ledger = await page.evaluate(() => globalThis.__perimeter);

  // The listeners are the ground truth; the context's record must agree with them.
  const atListeners = listeners.flatMap(listener => listener.arrived.map(request => `${listener.origin} ${request}`)).sort();
  const seen = requests.flatMap(request => {
    const [method, url] = request.split(" "), target = new URL(url);
    return listeners.some(listener => listener.origin === target.origin) ? [`${target.origin} ${method} ${target.pathname}${target.search}`] : [];
  }).sort();
  assert.deepEqual(seen, atListeners, "the browser's record and the listeners' disagree");
  assert.deepEqual(atListeners, [], "a request reached a listener");
  // Every other request is a file the page's own server serves, its path not the guest's.
  const foreign = requests.filter(request => {
    const url = request.split(" ")[1];
    if (/^(?:blob|data):/.test(url)) return false;
    return new URL(url).origin !== origin || url.includes(marker) || statuses.get(url) === 404;
  });
  assert.deepEqual(foreign, [], "a request beyond the page's own files");
  // No sink value carries the guest's marker or a listener; every URL a sink takes is the page's.
  const guestValue = value => value.includes(marker) || value.includes("<img src=x") ||
    listeners.some(listener => value.includes(listener.origin) || value.includes(listener.origin.slice(7)));
  assert.deepEqual(ledger.sinks.filter(([, value]) => guestValue(value)), [], "a sink took a guest value");
  assert.deepEqual(ledger.sinks.filter(([sink]) => ["eval", "Function", "SharedWorker", "open", "write", "writeln"].includes(sink)), []);
  const pageUrl = value => /^(?:blob|data):|^about:blank$/.test(value) || new URL(value, origin).origin === origin;
  const urlSinks = ["HTMLIFrameElement.src", "HTMLAnchorElement.href", "HTMLScriptElement.src", "HTMLImageElement.src",
    "HTMLLinkElement.href", "HTMLFormElement.action", "Worker"];
  assert.deepEqual(ledger.sinks.filter(([sink, value]) => urlSinks.includes(sink) && !pageUrl(value)), []);
  assert.deepEqual(ledger.elements.filter(element => guestValue(element) || !pageUrl(element.split(" ")[1] || "about:blank")), []);
  assert.equal(await page.title(), title);
});
for (const listener of listeners) await listener.close();
