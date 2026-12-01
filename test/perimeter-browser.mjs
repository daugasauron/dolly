// The perimeter's request and sink ledger (arch-03 plan, step 0). A hostile guest drives the
// modules its session has with a marker and the URLs of two listeners on 127.0.0.1 (one answers
// 404 without CORS, one answers with CORS). Recorded: every request of the browser context and
// every response, what arrives at the listeners, every value written to a sink that loads or
// runs code, markup or a URL, and every element added that loads or navigates. No session here
// has http@0, so nothing may reach a listener, every request of the page is a file its own
// server serves, and no sink value carries the marker or a listener's origin. Configurations:
// (c) the site's route for `default` with the policy { rules: [] }; (a) the same without a
// policy; (d) a page of one's own that calls boot() as docs/embedding.md writes it, with
// default's modules but nena@0 and no `http` option; (e) the same with a rule admitting the
// CORS listener.
// FAILS UNTIL STEP 1 of the plan (H1, tasks/20261201-143005-packages-network): packages@0
// fetches a directory the guest names without http@0, so in (a), (d) and (e) `amy server`
// reaches the listeners.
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

// The page of one's own that docs/embedding.md writes, its script a file (no inline script), at
// /perimeter-embed?policy=JSON for an `http` option with that policy.
const embedding = `<!doctype html><meta charset="utf-8"><link rel="icon" href="data:,">
<main id="dolly" style="position:fixed;inset:0"></main><script type="module" src="/perimeter-embed.mjs"></script>`;
const embeddingScript = `import { boot } from "/page/browser.mjs";
const modules = ["runtime", "display", "download", "input", "packages", "snapshot", "upload"]
  .map(name => new URL("/host/" + name + "/module.json", location.href).href);
const policy = new URL(location.href).searchParams.get("policy");
globalThis.embedded = await boot(document.querySelector("#dolly"), { images: new URL("/", location.href).href, image: "default",
  modules, ...policy ? { http: { policy: JSON.parse(policy) } } : {} });`;
async function handle(request, response, path, headers) {
  const [type, body] = { "/perimeter-embed": ["text/html", embedding], "/perimeter-embed.mjs": ["text/javascript", embeddingScript] }[path] ?? [];
  if (body) response.writeHead(200, { ...headers, "content-type": type }).end(body);
  return body !== undefined;
}

// Records PAGE's requests, responses and sink writes from before its first script.
async function record(page) {
  const requests = [], statuses = new Map();
  page.context().on("request", request => requests.push(`${request.method()} ${request.url()}`));
  page.context().on("response", response => statuses.set(response.url(), response.status()));
  await page.addInitScript(recordSinks);
  return { requests, statuses };
}

// Runs the hostile guest in PAGE, booted, whose session is the global API, and checks the ledger.
async function hostileGuest(label, page, api, origin, { requests, statuses }) {
  const submit = command => page.evaluate(([api, command]) => globalThis[api].submit(command), [api, command]);
  assert.equal(await page.evaluate(api => globalThis[api].hostModules.includes("http@0"), api), false, label);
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
  assert.deepEqual(seen, atListeners, `${label}: the browser's record and the listeners' disagree`);
  assert.deepEqual(atListeners, [], `${label}: a request reached a listener`);
  // Every other request is a file the page's own server serves, its path not the guest's.
  const foreign = requests.filter(request => {
    const url = request.split(" ")[1];
    if (/^(?:blob|data):/.test(url)) return false;
    return new URL(url).origin !== origin || url.includes(marker) || statuses.get(url) === 404;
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
  assert.deepEqual(ledger.sinks.filter(([sink, value]) => urlSinks.includes(sink) && !pageUrl(value)), [], label);
  assert.deepEqual(ledger.elements.filter(element => guestValue(element) || !pageUrl(element.split(" ")[1] || "about:blank")), [], label);
  assert.equal(await page.title(), title, label);
  await page.close();
}

await browserTest("perimeter", { image: "default", timeout: 600_000, server: { handle } }, async ({ browser, server, open }) => {
  const origin = server.origin;
  for (const [label, policy] of [["(c) the site, { rules: [] }", { rules: [] }], ["(a) the site, no policy", undefined]]) {
    let recorded;
    const { page } = await open({ policy, async setup(page) { recorded = await record(page); } });
    await hostileGuest(label, page, "__dolly", origin, recorded);
  }
  for (const [label, policy] of [["(d) an embedding, no http option", undefined],
    ["(e) an embedding, a rule for the CORS listener", { rules: [{ origin: answering.origin, pathPrefix: "/", methods: ["GET"] }] }]]) {
    const page = await browser.newPage();
    page.setDefaultTimeout(30000);
    const recorded = await record(page);
    await page.goto(`${origin}/perimeter-embed${policy ? `?policy=${encodeURIComponent(JSON.stringify(policy))}` : ""}`);
    await page.waitForFunction(() => globalThis.embedded);
    await page.evaluate(() => embedded.waitForInteractiveTerminal(/dolly:[^\n]*\$\s*$/, "the shell"));
    await hostileGuest(label, page, "embedded", origin, recorded);
  }
});
for (const listener of listeners) await listener.close();
