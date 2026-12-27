// The front page's windows (site/windows.mjs), under the site's own policy: a page of links marked
// data-window, each opening the default image in a frame. Three run at once, each with its own
// keys; a window moves, changes its size, is large and a window again; the page keeps its address
// and its place; Escape is the program's; work no save holds is asked about once; Back closes the
// newest; a closed one leaves no Worker behind; on a small screen a window covers the page.
// Usage: node test/windows-browser.mjs [chromium|firefox|webkit ...]
import assert from "node:assert/strict";
import { needsWebgpu } from "../scripts/package-domain.mjs";
import { siteContentSecurityPolicy } from "../scripts/serve.mjs";
import { browserTest } from "./browser.mjs";

const front = `<!doctype html><html lang="en"><meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1, interactive-widget=resizes-content">
  <title>front</title><body style="margin:0;padding-top:80px;background:#262626">
  <p><a href="./default/" data-window id="one">One</a> <a href="./default/#named-one" data-window="Second">Two</a> <a href="./default/" data-window id="three">Three</a> <a href="./marked/" data-window data-still data-needs-webgpu id="marked">Marked</a> <a href="#low" id="within">Low</a></p>
  <div style="height:2000px"></div><p id="low">low</p><a href="./own/" data-window id="own"><img src="./site/icon.svg" width="400" height="250" alt=""></a><a href="./default/" data-window data-prompt id="card"><img src="./site/icon.svg" width="400" height="250" alt=""></a><div style="height:2000px"></div><script type="module" src="./site/windows.mjs"></script></body></html>`;
// How the server treats a page whose context names a case (x-case): what is refused, or answered so many ms after the first request.
const cases = {
  error: { url: /^\/default\/$/, refuse: response => response.writeHead(502, { "content-type": "text/plain" }).end("no") },
  cut: { url: /^\/default\/$/, refuse: response => response.destroy() },
  "late page": { url: /^\/default\/$/, after: 20_000 },
  "late scripts": { url: /^\/site\/site\.mjs$/, after: 40_000 },
  "late kernel": { url: /^\/dist\/dolly\.wasm$/, after: 40_000 },
  "still kernel": { url: /^\/host\/runtime\/grower\.mjs$/, refuse: response => response.writeHead(200, { "content-type": "text/javascript", "cross-origin-embedder-policy": "require-corp" }).end() },
  "own page late": { url: /^\/own\/$/, after: 3000 },
  "own page cut": { url: /^\/own\/$/, refuse: response => response.destroy() },
  "own picture late": { url: /^\/own\/picture\.svg$/, after: 3000 },
  "late card image": { url: /^\/dist\//, after: 18_000 },
  "late image": { url: /^\/dist\//, after: 60_000 },
};
async function handle(request, response, path, headers) {
  const one = cases[request.headers["x-case"]];
  if (one?.url.test(request.url)) {
    if (one.refuse) return one.refuse(response), true;
    one.until ??= Date.now() + one.after;
    await new Promise(resolve => setTimeout(resolve, one.until - Date.now()));
  }
  if (request.url === "/own/picture.svg") {
    response.writeHead(200, { ...headers, "content-type": "image/svg+xml" }).end('<svg xmlns="http://www.w3.org/2000/svg" width="80" height="50"><rect width="80" height="50" fill="#a87d66"/></svg>');
    return true;
  }
  if (request.url === "/marked/") {
    const page = await (await fetch(`http://${request.headers.host}/default/`)).text();
    response.writeHead(200, { ...headers, "content-type": "text/html; charset=utf-8" }).end(request.method === "HEAD" ? undefined : needsWebgpu(page, "site/icon.svg"));
    return true;
  }
  if (request.url === "/own/") {
    response.writeHead(200, { ...headers, "content-type": "text/html; charset=utf-8" })
      .end(request.method === "HEAD" ? undefined : '<!doctype html><style>div::before { content: ""; position: fixed; inset: 0; background: url(./picture.svg) }</style><p>words</p><div></div>');
    return true;
  }
  if (path !== "/front") return false;
  response.writeHead(200, { ...headers, "content-type": "text/html; charset=utf-8" });
  response.end(request.method === "HEAD" ? undefined : front.replaceAll('"./', '"/'));
  return true;
}
const windowOf = (page, index) => {
  const section = page.locator(".dolly-window").nth(index);
  return { section, bar: section.locator("header"), title: section.locator(".title"), press: name => section.getByRole("button", { name, exact: true }).click() };
};
async function ready(page, index) {
  // From outside: a wait begun in a frame that is still empty does not see the page that comes.
  await page.waitForFunction(index => {
    const inside = document.querySelectorAll(".dolly-window iframe")[index]?.contentWindow;
    return ["ready", "failed"].includes(inside?.document?.documentElement?.dataset.dollyStatus) && inside.__dolly !== undefined;
  }, index, { timeout: 60_000 });
  const frame = await (await page.locator(".dolly-window iframe").nth(index).elementHandle()).contentFrame();
  await frame.evaluate(() => __dolly.waitForInteractiveTerminal(/dolly:[^\n]*\$\s*$/, "shell"));
  return frame;
}
// A command by the keyboard, whichever window has the keys; its result in FRAME.
async function typed(page, frame, command) {
  const sequence = await frame.evaluate(() => __dolly.terminal.currentResultSequence());
  await page.keyboard.type(`${command}\n`);
  return frame.evaluate(sequence => __dolly.terminal.waitForResult(sequence), sequence);
}
// A demo's window on a page of its own whose requests the server treats as cases[name].
async function demoOf(browser, server, name, id = "one", gpu = {}) {
  delete cases[name]?.until;
  const context = await browser.newContext({ extraHTTPHeaders: { "x-case": name } }), page = await context.newPage();
  await page.addInitScript(tellWorkers);
  await page.addInitScript(gpu => Object.defineProperty(navigator, "gpu", { value: gpu }), gpu);
  await page.goto(`${server.origin}/front`);
  await page.waitForFunction(() => document.querySelector('link[href$="windows.css"]')?.sheet);
  // Every sentence the window says, with its time.
  await page.evaluate(id => {
    const opened = performance.now();
    globalThis.said = [];
    new MutationObserver(records => {
      for (const { addedNodes, removedNodes } of records) for (const [nodes, word] of [[addedNodes, "said"], [removedNodes, "gone"]]) {
        for (const node of nodes) if (node.matches?.("p[role=alert]")) said.push([word, node.firstChild.textContent, performance.now() - opened]);
      }
    }).observe(document.body, { childList: true, subtree: true });
    if (id === "one") document.querySelector("#one").dataset.still = "";
    document.querySelector(`#${id}`).click();
  }, id);
  return { page, said: () => page.evaluate(() => said), close: () => context.close() };
}
const LOST = "Its page did not load.";
const box = locator => locator.boundingBox();
const workers = page => page.workers().length;
// In every page of a context: the Workers a window's page has made and not ended, told to the page around it, which stays.
function tellWorkers() {
  if (top === globalThis.window) { Object.assign(globalThis, { made: 0, unended: new Set() }); return; }
  const around = top;
  globalThis.Worker = class extends Worker {
    #told;
    constructor(url, options) { super(url, options); this.#told = { url: String(url) }; around.made++; around.unended.add(this.#told); }
    terminate() { super.terminate(); around.unended.delete(this.#told); }
  };
}
// The closed windows' pages have ended every Worker they made, and make none afterwards.
async function endedWorkers(page) {
  await page.waitForFunction(() => !document.querySelector(".dolly-window"));
  await page.waitForTimeout(500);
  assert.deepEqual(await page.evaluate(() => [...unended]), [], "a closed window's page has ended its Workers");
}
// And the browser has none left, where each window closed after its image was ready: a Worker ended
// within milliseconds of its making Firefox may keep for as long as the page around the window lives.
async function noWorkers(page) {
  await endedWorkers(page);
  assert.ok(await page.evaluate(() => made > 0));
  for (let tries = 0; workers(page) && tries < 100; ++tries) await page.waitForTimeout(100);
  assert.equal(workers(page), 0, "a closed window leaves no Worker");
}

await browserTest("windows", { image: "default", timeout: 400_000,
  server: { handle, responseHeaders: { "content-security-policy": siteContentSecurityPolicy } } }, async ({ name, browser, server }) => {
  const page = await browser.newPage({ viewport: { width: 1280, height: 800 } });
  const refused = [];
  // Before the image's own listeners, which end a key's way.
  await page.addInitScript(() => addEventListener("keydown", ({ key }) => { globalThis.lastKey = key; }, { capture: true }));
  await page.addInitScript(tellWorkers);
  page.on("console", message => { if (/Content.Security.Policy/i.test(message.text())) refused.push(message.text()); });
  await page.goto(`${server.origin}/front`);
  assert.equal(await page.evaluate(() => crossOriginIsolated), true);
  await page.waitForFunction(() => document.querySelector('link[href$="windows.css"]')?.sheet);
  assert.equal(await page.locator("iframe").count(), 0, "nothing starts before a click");
  const address = page.url();
  await page.evaluate(() => scrollTo(0, 30));

  await page.locator("#one").click();
  const first = await ready(page, 0);
  assert.equal(await first.evaluate(() => crossOriginIsolated), true);
  assert.equal(await typed(page, first, "echo one > /tmp/which"), 0);
  assert.equal(await first.evaluate(() => __dolly.submit("test -e /tmp/opened-with")), 1);

  await page.getByText("Two").click();
  const second = await ready(page, 1);
  assert.equal(await windowOf(page, 1).title.textContent(), "Second");
  assert.equal(await second.evaluate(() => __dolly.submit("test \"$(cat /tmp/opened-with)\" = named-one")), 0);
  // By the function's own way in: the link lies under the windows.
  await page.evaluate(() => document.querySelector("#three").click());
  const third = await ready(page, 2);
  assert.equal(await typed(page, third, "echo three > /tmp/which"), 0);
  assert.equal(await second.evaluate(() => __dolly.submit("test -e /tmp/which")), 1, "each window is a machine of its own");

  // A link within the page scrolls it; the windows stay, and Back is still theirs.
  const steps = await page.evaluate(() => history.length);
  await page.evaluate(() => document.querySelector("#within").click());
  await page.waitForFunction(() => scrollY > 1000);
  await page.waitForTimeout(300);
  assert.equal(await page.locator(".dolly-window").count(), 3);
  assert.equal(await page.evaluate(() => history.length), steps);
  await page.evaluate(() => scrollTo(0, 30));

  // A press in the first brings it, and the keys, to the front.
  const at = await box(page.locator(".dolly-window iframe").first());
  await page.mouse.click(at.x + 12, at.y + 40);
  await page.waitForFunction(() => document.querySelector(".dolly-window.front") === document.querySelector(".dolly-window"));
  assert.equal(await typed(page, first, "test \"$(cat /tmp/which)\" = one"), 0);

  // Moved by its bar, sized by its corner; the display follows.
  const held = windowOf(page, 0), before = await box(held.section), title = await box(held.title);
  await page.mouse.move(title.x + 60, title.y + 10);
  await page.mouse.down();
  await page.mouse.move(title.x + 20, title.y + 70, { steps: 5 });
  await page.mouse.up();
  const moved = await box(held.section);
  assert.deepEqual([moved.x - before.x, moved.y - before.y, moved.width, moved.height].map(Math.round),
    [-40, 60, before.width, before.height].map(Math.round));
  await page.mouse.move(moved.x + moved.width + 1, moved.y + moved.height + 1);
  await page.mouse.down();
  await page.mouse.move(moved.x + moved.width - 199, moved.y + moved.height - 99, { steps: 5 });
  await page.mouse.up();
  const sized = await box(held.section);
  assert.deepEqual([sized.width, sized.height].map(Math.round), [moved.width - 200, moved.height - 100].map(Math.round));

  // Large and a window again, by its button alone. Escape is the program's.
  await held.press("Large");
  assert.deepEqual(await box(held.section), { x: 0, y: 0, width: 1280, height: 800 });
  await page.keyboard.press("Escape");
  await first.waitForFunction(() => globalThis.lastKey === "Escape");
  assert.equal(await page.locator(".dolly-window.large").count(), 1);
  await held.press("As a window");
  assert.deepEqual(await box(held.section), sized);

  // Its bar let go at an edge of the page gives it that half, or all of it; dragged off it has its own size again.
  const width = await page.evaluate(() => document.documentElement.clientWidth);
  const drag = async (toX, toY) => {
    const { x, y } = await box(held.title);
    await page.mouse.move(x + 60, y + 10);
    await page.mouse.down();
    await page.mouse.move(toX, toY, { steps: 5 });
    const shown = await page.locator(".dolly-window-target").count();
    await page.mouse.up();
    assert.equal(await page.locator(".dolly-window-target").count(), 0);
    return shown;
  };
  assert.equal(await drag(2, 300), 1);
  assert.deepEqual(await box(held.section), { x: 0, y: 0, width: width / 2, height: 800 });
  assert.equal(await drag(width - 2, 300), 1);
  assert.deepEqual(await box(held.section), { x: width / 2, y: 0, width: width / 2, height: 800 });
  assert.equal(await drag(600, 2), 1);
  assert.equal(await page.locator(".dolly-window.large").count(), 1);
  assert.equal(await drag(500, 200), 0);
  const loose = await box(held.section);
  assert.deepEqual([loose.width, loose.height].map(Math.round), [sized.width, sized.height].map(Math.round));
  assert.ok(loose.x < 500 && loose.x + loose.width > 500, "the bar is under the pointer");
  await page.mouse.click(loose.x + 60, loose.y + 10);
  assert.deepEqual(await box(held.section), loose, "a press alone moves nothing");
  Object.assign(sized, loose);

  // While a program holds the mouse the bar names the key that gives it back, and then Close is reached.
  const hint = held.section.getByText("Esc: mouse back");
  assert.equal(await hint.isVisible(), false);
  await first.evaluate(() => addEventListener("click", () => document.body.requestPointerLock(), { once: true }));
  await page.mouse.click(sized.x + sized.width / 2, sized.y + sized.height / 2);
  await page.waitForTimeout(500);
  const locked = await first.evaluate(() => document.pointerLockElement !== null);
  // Playwright's WebKit gives no program the mouse.
  if (!locked) assert.equal(name, "webkit");
  assert.equal(await hint.isVisible(), locked);
  await first.evaluate(() => document.exitPointerLock());
  await hint.waitFor({ state: "hidden" });

  // A wheel over a window stays in it; beside it, it moves the page.
  await page.mouse.move(sized.x + sized.width / 2, sized.y + sized.height / 2);
  await page.mouse.wheel(0, 200);
  await page.waitForTimeout(300);
  assert.equal(await page.evaluate(() => scrollY), 30);
  await page.mouse.move(5, 790);
  await page.mouse.wheel(0, 200);
  await page.waitForFunction(() => scrollY > 30);
  await page.waitForTimeout(500);
  const place = await page.evaluate(() => scrollY);

  // Back while a bar is held at the edge: the place shown goes with its window.
  await page.evaluate(() => document.querySelector("#three").click());
  await ready(page, 3);
  const last = await box(windowOf(page, 3).title);
  await page.mouse.move(last.x + 60, last.y + 10);
  await page.mouse.down();
  await page.mouse.move(2, 300, { steps: 5 });
  await page.locator(".dolly-window-target").waitFor();
  await page.evaluate(() => history.back());
  await page.waitForFunction(() => document.querySelectorAll(".dolly-window").length === 3);
  assert.equal(await page.locator(".dolly-window-target").count(), 0);
  await page.mouse.up();

  // Work no save holds: asked about, kept, then closed.
  await first.evaluate(() => addEventListener("beforeunload", event => event.preventDefault()));
  await held.press("Close");
  await held.press("Keep open");
  assert.equal(await page.locator(".dolly-window").count(), 3);
  await held.press("Close");
  await held.press("Close without saving");
  assert.equal(await page.locator(".dolly-window").count(), 2);
  // Back closes the newest, then the other.
  await page.waitForFunction(() => history.state?.dollyWindows === 2);
  await page.evaluate(() => history.back());
  await page.waitForFunction(() => document.querySelectorAll(".dolly-window").length === 1);
  assert.equal(await windowOf(page, 0).title.textContent(), "Second");

  // Memory the browser refused comes with a new tab only, any other failure perhaps with another try.
  await second.evaluate(() => {
    document.body.append(Object.assign(document.createElement("p"), { id: "refusal", textContent: "the browser refused the kernel 4096 MiB of shared memory" }));
    document.documentElement.dataset.dollyStatus = "failed";
  });
  await page.locator(".dolly-window p[role=alert]").getByText("Close the tab").waitFor();
  assert.equal(await page.locator(".dolly-window p[role=alert] button").count(), 0);
  await second.evaluate(() => { document.querySelector("#refusal").remove(); document.documentElement.dataset.dollyStatus = "ready"; });
  // An image that failed is said, with what may help.
  await second.evaluate(() => { document.documentElement.dataset.dollyStatus = "failed"; });
  await page.locator(".dolly-window p[role=alert]").getByRole("button", { name: "Try again" }).click();
  assert.equal(await (await ready(page, 0)).evaluate(() => __dolly.submit("true")), 0);
  await page.evaluate(() => history.back());
  await page.waitForFunction(() => !document.querySelector(".dolly-window"));
  assert.equal(page.url(), address);
  assert.equal(await page.evaluate(() => scrollY), place);
  await noWorkers(page);
  assert.deepEqual(refused, []);

  // A demo's picture lies over its frame and takes no key.
  await page.evaluate(() => { Object.defineProperty(navigator, "gpu", { value: {}, configurable: true }); scrollTo(0, 0); document.querySelector("#one").dataset.still = ""; document.querySelector("#one").click(); });
  await page.locator(".dolly-window .still").waitFor();
  const quiet = await ready(page, 0);
  assert.equal(await typed(page, quiet, "true"), 0, "the picture takes no key");
  // A stand-in for a program that takes the input and draws after 10 s: no pointer record comes to it, its
  // cover stays until then and nothing is said. Then it ends: the window says so, and starts it again.
  await quiet.evaluate(() => {
    const { inputTransport } = __dolly, { pushPointer, leased } = inputTransport;
    globalThis.records = [];
    inputTransport.pushPointer = function (...record) { records.push(record.slice(0, 3)); return pushPointer.apply(this, record); };
    inputTransport.leased = () => true;
    globalThis.ends = () => { inputTransport.leased = leased; document.querySelector("#gpu-display").parentElement.hidden = true; };
  });
  await page.waitForTimeout(10_000);
  assert.equal(await page.locator(".dolly-window .still").count(), 1);
  await quiet.evaluate(() => {
    const canvas = Object.assign(document.createElement("canvas"), { id: "gpu-display" });
    document.body.appendChild(document.createElement("div")).appendChild(canvas);
    Object.defineProperty(__dolly, "gpu", { value: { stats: { presents: 1 } } });
  });
  await page.waitForFunction(() => !document.querySelector(".dolly-window .still"));
  await page.waitForTimeout(5000);
  assert.equal(await page.locator(".dolly-window p[role=alert]").count(), 0);
  assert.deepEqual(await quiet.evaluate(() => records), []);
  await quiet.evaluate(() => ends());
  await page.locator(".dolly-window p[role=alert]").getByText("This demo has ended.").waitFor();
  assert.deepEqual(await quiet.evaluate(() => records), []);
  await page.locator(".dolly-window p[role=alert]").getByRole("button", { name: "Start again" }).click();
  // A program that leaves its prompt without a picture has ended too.
  await ready(page, 0);
  await page.locator(".dolly-window p[role=alert]").getByRole("button", { name: "Close the window" }).waitFor({ timeout: 60_000 });
  await windowOf(page, 0).press("Close");
  await page.evaluate(() => { delete document.querySelector("#one").dataset.still; });
  await noWorkers(page);
  // Without WebGPU the window says so at once; closed as soon as its page has made a Worker.
  {
    const demo = await demoOf(browser, server, "none", "one", null);
    assert.match(await demo.page.locator(".dolly-window p[role=alert]").textContent(), /WebGPU/);
    assert.equal(await demo.page.locator(".dolly-window .still").count(), 0);
    await demo.page.waitForFunction(() => made > 0);
    await windowOf(demo.page, 0).press("Close");
    await endedWorkers(demo.page);
    await demo.close();
  }

  // A demo that needs WebGPU, in a window and at its own address: without an adapter its picture, a sentence and
  // the way back, for longer than a page may be silent, and nothing of it asked for; with one it runs as any other.
  for (const [gpu, provider] of Object.entries({ "no WebGPU": undefined, "no adapter": null, "an adapter": {} })) {
    const context = await browser.newContext({ viewport: { width: 1280, height: 800 } }), page = await context.newPage(), asked = [];
    await page.addInitScript(provider => Object.defineProperty(navigator, "gpu", { value: provider === undefined ? undefined : { requestAdapter: async () => provider } }), provider);
    page.on("request", request => asked.push(new URL(request.url()).pathname));
    await page.goto(`${server.origin}/front`);
    await page.waitForFunction(() => document.querySelector('link[href$="windows.css"]')?.sheet);
    asked.length = 0;
    await page.evaluate(() => document.querySelector("#marked").click());
    if (provider) assert.equal(await typed(page, await ready(page, 0), "true"), 0);
    else {
      const inside = page.frameLocator(".dolly-window iframe");
      await inside.getByText("needs WebGPU").waitFor();
      await page.waitForFunction(() => !document.querySelector(".dolly-window .still"));
      await page.waitForTimeout(16_000);
      assert.equal(await page.locator(".dolly-window p[role=alert]").count(), 0, gpu);
      assert.deepEqual(asked.filter(path => !/^\/(?:marked\/|site\/|dist\/IosevkaTerm-SemiBold-page\.woff$)/.test(path)), [], gpu);
      assert.equal(await inside.locator("img").evaluate(({ complete, naturalWidth }) => complete && naturalWidth > 0), true);
      await inside.getByRole("link", { name: "Back" }).click();
      await page.locator(".dolly-window").waitFor({ state: "detached" });
      assert.equal(new URL(page.url()).pathname, "/front");
    }
    await page.goto(`${server.origin}/marked/`);
    if (provider) {
      await page.waitForFunction(() => globalThis.__dolly !== undefined, undefined, { timeout: 60_000 });
      assert.equal(await page.evaluate(() => document.documentElement.dataset.dollyStatus), "ready");
    } else {
      await page.getByText("needs WebGPU").waitFor();
      assert.equal(workers(page), 0, gpu);
      await page.getByRole("link", { name: "Back" }).click();
      await page.waitForURL(`${server.origin}/`);
    }
    await context.close();
  }

  // A demo's picture stays however long its program draws nothing, says so and offers another try. The
  // page's clock is put on; the program is a sleeping one, its first frame the count it is known by.
  {
    const demo = await demoOf(browser, server, "none"), still = demo.page.locator(".dolly-window .still");
    const later = by => demo.page.evaluate(by => { const now = performance.now.bind(performance); performance.now = () => now() + by; }, by);
    const inside = await ready(demo.page, 0);
    await inside.evaluate(() => { __dolly.submit("sleep 600"); });
    await later(25_000);
    await still.getByText("its program still starts").waitFor();
    assert.equal(await still.getByRole("button").count(), 0);
    await later(100_000);
    await still.getByRole("button", { name: "Try again" }).click();
    const next = await ready(demo.page, 0);
    assert.equal(await still.count(), 1);
    await next.evaluate(() => { __dolly.submit("sleep 600"); });
    await later(25_000);
    await still.getByText("its program still starts").waitFor();
    await next.evaluate(() => { Object.defineProperty(__dolly, "gpu", { value: { stats: { presents: 1 } } }); });
    await still.waitFor({ state: "detached" });
    assert.deepEqual(await demo.said(), []);
    await demo.close();
  }

  // A demo's page that is refused is said, and only then.
  for (const [refusal, leave] of [["error", "Close"], ["cut", "Close"], ["cut", "Back"]]) {
    const demo = await demoOf(browser, server, refusal);
    // What is thrown: WebKit also prints a line for every look at such a frame, which Playwright calls a page error.
    await demo.page.evaluate(() => {
      globalThis.thrown = [];
      addEventListener("error", ({ message }) => thrown.push(message));
    });
    await demo.page.locator(".dolly-window p[role=alert]").getByRole("button", { name: "Try again" }).waitFor({ timeout: 10_000 });
    assert.deepEqual((await demo.said()).map(([word, text]) => [word, text]), [["said", LOST]], refusal);
    if (leave === "Back") await demo.page.evaluate(() => history.back());
    else await demo.page.locator(".dolly-window header .close").click();
    await demo.page.locator(".dolly-window").waitFor({ state: "detached", timeout: 5_000 });
    assert.deepEqual(await demo.page.evaluate(() => thrown), [], `${refusal}, ${leave}`);
    await demo.close();
  }
  // A card's picture is there from the tap until the demo's own page shows its own, and goes when that page is refused.
  for (const late of ["own page late", "own picture late", "own page cut"]) {
    const began = Date.now(), demo = await demoOf(browser, server, late, "own"), still = demo.page.locator(".dolly-window .still");
    await demo.page.waitForFunction(() => document.querySelector("#own img").naturalWidth > 0);
    // Closed while its picture is on its way, and opened again.
    if (late === "own picture late") { while (!cases[late].until) await demo.page.waitForTimeout(20); await demo.page.waitForTimeout(300); }
    // Seen in the turn of the tap: before the page behind it can have come.
    assert.equal(await demo.page.evaluate(() => {
      globalThis.thrown = [];
      addEventListener("error", ({ message }) => thrown.push(message));
      document.querySelector(".dolly-window header .close").click();
      document.querySelector("#own").click();
      const window = document.querySelector(".dolly-window"), still = window.querySelector(".still");
      globalThis.gone = new Promise(resolve => new MutationObserver(() => { if (!still.isConnected) resolve(Date.now()); }).observe(window, { childList: true }));
      return still?.querySelector("img")?.src.endsWith("/site/icon.svg");
    }), true, late);
    if (late === "own page cut") {
      await demo.page.locator(".dolly-window p[role=alert]").getByRole("button", { name: "Try again" }).waitFor({ timeout: 10_000 });
      assert.equal(await still.count(), 0);
      await demo.page.waitForTimeout(500);
      assert.deepEqual(await demo.page.evaluate(() => thrown), [], late);
    } else {
      await still.waitFor({ state: "detached", timeout: 20_000 });
      assert.deepEqual(await demo.said(), [], late);
      assert(await demo.page.evaluate(() => gone) - began >= cases[late].after, late);
    }
    await demo.close();
  }
  // A page that loads under its heading alone stays behind the card's picture until its program is ready; a long wait is said there.
  {
    const demo = await demoOf(browser, server, "late card image", "card");
    await demo.page.locator(".dolly-window .still .line").getByText("Still loading").waitFor({ timeout: 25_000 });
    assert.equal(await demo.page.evaluate(() => new Promise(resolve => {
      const window = document.querySelector(".dolly-window"), still = window.querySelector(".still");
      new MutationObserver(() => { if (!still.isConnected) resolve(window.querySelector("iframe").contentDocument.documentElement.dataset.dollyStatus); }).observe(window, { childList: true });
    })), "ready");
    assert.deepEqual(await demo.said(), []);
    // The same image where no prompt is promised: a shell that may still start a program is no picture.
    await demo.page.evaluate(() => { document.querySelector(".dolly-window header .close").click(); delete document.querySelector("#card").dataset.prompt; document.querySelector("#card").click(); });
    await ready(demo.page, 0);
    await demo.page.waitForTimeout(2000);
    assert.equal(await demo.page.locator(".dolly-window .still").count(), 1);
    // Nor is a program's first frame, a bar over a dark field; the one with its text on it is.
    const frameWith = lines => demo.page.evaluate(lines => {
      const { __dolly: dolly } = document.querySelector(".dolly-window iframe").contentWindow, image = new ImageData(400, 800);
      image.data.fill(255);
      for (let at = 0; at < image.data.length; at += 4) {
        const x = at / 4 % 400, y = Math.floor(at / 1600), lit = y < 40 ? x < 55 : y % 40 < 2 && y < 40 + lines * 40;
        image.data.set(lit ? [242, 211, 92] : y < 440 ? [0, 0, 0] : [28, 28, 28], at);
      }
      dolly.transport.graphicsActive = () => true;
      Object.defineProperty(dolly, "frame", { value: async () => image, configurable: true });
    }, lines);
    await frameWith(0);
    await demo.page.waitForTimeout(1000);
    assert.equal(await demo.page.locator(".dolly-window .still").count(), 1);
    await frameWith(10);
    await demo.page.locator(".dolly-window .still").waitFor({ state: "detached", timeout: 5_000 });
    await demo.close();
  }
  // A start that stands before its kernel, whose files are here, is said.
  {
    const demo = await demoOf(browser, server, "still kernel");
    await demo.page.locator(".dolly-window p[role=alert]").getByRole("button", { name: "Try again" }).waitFor({ timeout: 40_000 });
    assert.deepEqual((await demo.said()).map(([word, text]) => [word, text]), [["said", "Its start stands still."]]);
    await demo.close();
  }
  // Waiting for any of it is no refusal: 20 s for the page, 40 s for the kernel, 60 s for the image. The page's own scripts, 40 s late, are missed after 15 s, and the sentence goes when they come.
  if (name === "chromium") {
    await Promise.all([["late page", []], ["late image", []], ["late kernel", []], ["late scripts", [["said", LOST], ["gone", LOST]]]].map(async ([late, expected]) => {
      const demo = await demoOf(browser, server, late);
      await demo.page.waitForFunction(() => document.querySelector(".dolly-window iframe").contentDocument?.documentElement?.dataset.dollyStatus === "ready", null, { timeout: 150_000 });
      const said = await demo.said();
      console.log(late, JSON.stringify(said));
      assert.deepEqual(said.map(([word, text]) => [word, text]), expected, late);
      await demo.close();
    }));
  }

  // By the keyboard alone: in, the program's own Tab, out to the bar, and closed.
  await page.locator("#one").focus();
  await page.keyboard.press("Enter");
  const keyed = await ready(page, 0);
  assert.match(await windowOf(page, 0).bar.textContent(), /Ctrl\+Shift\+X/);
  await page.keyboard.press("Tab");
  assert.equal(await page.evaluate(() => document.activeElement.tagName), "IFRAME", "Tab is the program's");
  await page.keyboard.press("Control+Shift+KeyX");
  assert.equal(await page.evaluate(() => document.activeElement.title), "Close");
  await page.keyboard.press("Tab");
  assert.equal(await typed(page, keyed, "true"), 0, "Tab leads back, and no modifier is held");
  await page.keyboard.press("Control+Shift+KeyX");
  await page.keyboard.press("Enter");
  await page.waitForFunction(() => !document.querySelector(".dolly-window"));
  await noWorkers(page);

  // On a small screen a window covers the page, with its bar's way out.
  await page.setViewportSize({ width: 390, height: 844 });
  await page.evaluate(() => scrollTo(0, 0));
  await page.locator("#one").click();
  await ready(page, 0);
  assert.deepEqual(await box(windowOf(page, 0).section), { x: 0, y: 0, width: 390, height: 844 });
  // The page behind stands still, and what was tapped is in view again after the phone was turned.
  await page.mouse.move(100, 20);
  await page.mouse.wheel(0, 600);
  await page.waitForTimeout(300);
  assert.equal(await page.evaluate(() => scrollY), 0);
  await page.evaluate(() => {
    const sheet = new CSSStyleSheet();
    sheet.replaceSync("@media (orientation: landscape) { body { padding-top: 1500px !important; } }");
    document.adoptedStyleSheets.push(sheet);
  });
  await page.setViewportSize({ width: 844, height: 390 });
  await windowOf(page, 0).press("Close");
  await page.waitForFunction(() => !document.querySelector(".dolly-window") && !history.state?.dollyWindows);
  const opener = await box(page.locator("#one"));
  assert.ok(opener.y >= 0 && opener.y + opener.height <= 390, JSON.stringify(opener));
  await page.setViewportSize({ width: 390, height: 844 });

  // Loaded anew with a window open, as a phone does by itself: Back closes the next window.
  await page.locator("#one").click();
  await page.reload();
  await page.locator("#one").click();
  await page.locator(".dolly-window").waitFor();
  await page.evaluate(() => history.back());
  await page.locator(".dolly-window").waitFor({ state: "detached" });
  // The next window, opened while the last one's step back is under way, stays, and Back closes it.
  await page.locator("#one").click();
  await page.evaluate(() => {
    document.querySelector(".dolly-window header .close").click();
    document.querySelector("#one").click();
  });
  await page.waitForTimeout(500);
  assert.equal(await page.locator(".dolly-window").count(), 1);
  await page.evaluate(() => history.back());
  await page.locator(".dolly-window").waitFor({ state: "detached" });
  assert.equal(page.url(), address);
  await endedWorkers(page);
  await page.close();
  console.log(`${name}: windows ok`);
});
