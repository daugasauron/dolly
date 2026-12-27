// The perimeter's request and sink ledger (arch-03 plan, step 0). A hostile guest drives the
// modules its session has with a marker and the URLs of two listeners on 127.0.0.1 (one answers
// 404 without CORS, one answers with CORS). Recorded: every request of the browser context and
// every response, in Chromium also every request DevTools sees, what arrives at the listeners, every value written to a sink that loads or
// runs code, markup or a URL, and every element added that loads or navigates. Without http@0
// nothing may reach a listener; with it only the requests of the callers that ask the policy;
// every other request of the page is a file its own server serves, and no sink value carries the
// marker or a listener's origin. Configurations: (b) the site's route for `system` with every
// module, no policy; (c) the site's route for `default` with the policy { rules: [] }; (a) the same without a policy; (d) a page of one's own that calls boot()
// as docs/embedding.md writes it, with default's modules but nena@0 and no `http` option; (e) the
// same with a rule admitting the CORS listener.
// Usage: node test/perimeter-browser.mjs [chromium|firefox ...]
import { setTimeout as delay } from "node:timers/promises";
import assert from "node:assert/strict";
import { browserTest, routeAttributes, workbench } from "./browser.mjs";
import { siteReference } from "../page/static-asset.mjs";
import catalog from "../dist/dolly-images.json" with { type: "json" };
import { hostManifests } from "../host/manifests.mjs";
import { answering, checkLedger, closeListeners, devtoolsRecorder, launch, marker, record, silent, startLedger } from "./perimeter.mjs";

// Chromium's DevTools record of the test running, null in Firefox.
let devtools = null;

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

// Runs the hostile guest in PAGE, booted, whose session is the global API, and checks the ledger.
// With http@0 the guest's requests may reach the listeners under the paths ALLOWED, through the
// callers that ask the policy (amy's /leak/, curl's /curl/, a build's /source/), never with the page's cookie or a
// referer; DIRECTORIES are amy's, EXTRA(submit, page) further commands.
async function hostileGuest(label, page, api, origin, recorded, { http = false, allowed = [],
  directories = [`${silent.origin}/leak/${marker}/`, `${answering.origin}/leak/${marker}/`, `${origin}/leak/${marker}/`], extra, offered } = {}) {
  const submit = command => page.evaluate(([api, command]) => globalThis[api].submit(command), [api, command]);
  assert.equal(await page.evaluate(api => globalThis[api].hostModules.includes("http@0"), api), http, label);
  const title = await page.title();
  startLedger(devtools);
  // packages@0: another directory, the path the guest's.
  for (const directory of directories) await submit(`amy server ${directory}; amy list; amy install ${marker}`);
  await extra?.(submit, page);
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
  await checkLedger(label, page, origin, recorded, { allowed, offered, devtools });
  assert.equal(await page.title(), title, label);
  await page.close();
}

// (b): the site's route for `system` with every module the repository builds (http@0 among them),
// no policy (the site's admits every URL), the page's cookie set for its host: the guest's own
// requests arrive, as curl's, amy's and a build's SOURCE row's alone and without the cookie;
// html@0 shows a document whose every URL is a listener's and closes; recipes whose FROM or
// INSTALL name a listener are refused before anything is fetched.
const hostileDocument = `<p>report</p><img src="${silent.origin}/html/img"><a href="${silent.origin}/html/a">a</a>
<link rel="stylesheet" href="${silent.origin}/html/css"><iframe src="${silent.origin}/html/iframe"></iframe>
<form action="${silent.origin}/html/form"><button>Send</button></form><div style="background:url(${silent.origin}/html/style)">x</div>`;
const system = catalog.images.find(({ image }) => image === "system");
const pin = `${siteReference(system.dollyfile)} ${system.sha256}`, zero = "0".repeat(64), host = silent.origin.slice(7);
const head = `DOLLY 8\nAPPLICATION perimeter\n${system.hostRequirements.map(module => `REQUIRES HOST ${module}\n`).join("")}`;
const recipes = {
  "source.dolly": `${head}FROM ${pin}\nSOURCE ${silent.origin}/source/x ${zero} /x\n` +
    `SOURCE /\\${host}/source-site/x ${zero} /y\nENTRY /bin/slop\n`,
  ...Object.fromEntries([`FROM ///${host}/from/x ${zero}`, `FROM /\\${host}/from/x ${zero}`, `FROM ${silent.origin}/from/x ${zero}`,
    `FROM ${pin}\nINSTALL ///${host}/install/x ${zero}`, `FROM ${pin}\nINSTALL /\\${host}/install/x ${zero}`]
    .map((rows, index) => [`refused-${index}.dolly`, `${head}${rows}\nENTRY /bin/slop\n`])),
};
// A C program of the image's cc (fixtures/perimeter-guest.c) drives gpu@0, audio@0, touch@0,
// threads@0, dso@0 and stack@0 with the marker and a listener's URL in what it hands the page, and
// the page's console@0 runs a shell that prints them: each mode's status is printed, the ledger
// judges what it caused. Without an adapter (Firefox headless) gpu's OPEN fails, as it should.
async function guestProgram(submit, page, origin) {
  const run = async command => {
    const status = await submit(command);
    console.log(`  ${status} ${command}`);
    return status;
  };
  const libraries = "-ldolly-gpu -ldolly-audio -ldolly-touch";
  assert.equal(await run(`mkdir -p /tmp/guest && cd /tmp/guest && curl -fsS ${origin}/fixture/perimeter-guest.c -o guest.c && ` +
    `cc -O1 -pthread guest.c ${libraries} -o guest && cc -O1 -shared -DLIBRARY guest.c -o library.so && ` +
    `cc -O1 -rdynamic guest.c ${libraries} -o guest-dso && cc -O2 guest.c ${libraries} -o plain && stack-wrap plain -o deep`), 0);
  for (const mode of ["gpu", "audio", "touch"]) {
    await run(`/tmp/guest/guest ${mode} ${marker} ${silent.origin}`);
    console.log(`    ${(await page.evaluate(() => __dolly.visibleTerminalText())).trim().split("\n").slice(-5, -1).join("\n    ")}`);
  }
  assert.equal(await run(`/tmp/guest/guest threads ${marker} ${silent.origin}`), 0);
  assert.equal(await run(`/tmp/guest/guest-dso dso ${marker} ${silent.origin} /tmp/guest/library.so`), 0);
  assert.equal(await run(`/tmp/guest/deep deep ${marker} ${silent.origin}`), 0);
  const consoled = await page.evaluate(async ([marker, origin]) => {
    const handle = await __dolly.openConsole({ argv: ["/bin/slop"] }), reader = handle.output.getReader();
    await handle.write(`printf '\\033]8;;${origin}/console\\033\\\\${marker}\\033]8;;\\033\\\\ <img src="${origin}/console">\\n'; exit 0\r`);
    let bytes = 0;
    for (let read; !(read = await reader.read()).done;) bytes += read.value.length;
    return { bytes, status: await handle.exited };
  }, [marker, silent.origin]);
  assert.equal(consoled.status, 0, JSON.stringify(consoled));
}

// The addresses hostileLinks gives that the page's note may show, as the browser reads them.
const givenAddresses = ["https://example.com/%3Cimg%20src=x%3E?a=%22b#c", "https://example.com/"];
// href@0: a name that is not the page's offers nothing, whatever it holds; the page's own offers its
// own URL and text, whatever header comes with it, and opens no tab: only the user's click does.
async function hostileLinks(submit, page, origin) {
  const service = "https://href.dolly.invalid", offer = () => page.evaluate(() => __dolly.hrefOffer);
  const tabs = page.context().pages().length;
  for (const name of [marker, `${silent.origin}/href`, `/${host}/href`, `%2F%2F${host}`, "<img src=x>", "javascript:alert(1)"]) {
    assert.notEqual(await submit(`curl -gsSf '${service}/${name}'`), 0, name);
  }
  assert.notEqual(await submit(`curl -sSf --data '${silent.origin}/href' ${service}/about`), 0);
  assert.notEqual(await submit(`curl -sSf '${service}/about?${marker}'`), 0);
  assert.equal(await offer(), null);
  assert.equal(await submit(`curl -sSf -H 'X-Href: ${silent.origin}/${marker}' ${service}/about`), 0);
  assert.equal(await offer(), `${origin}/docs/`);
  assert.equal(await page.locator("#href-offer a").textContent(), "The page's own link ↗");
  assert.ok(!(await page.locator("#href-offer").innerHTML()).includes(marker));
  assert.equal(page.context().pages().length, tabs);
  await page.locator("#href-offer").getByRole("button", { name: "Dismiss" }).click();
  assert.equal(await offer(), null);
  // An address of the guest's own: none but a web address elsewhere is offered, whole and as text, and
  // neither a click too early nor an Enter opens it.
  const give = address => submit(`curl -sSf --data-binary '${address}' ${service}/`);
  for (const address of ["javascript:alert(1)", "data:text/html,x", "blob:https://example.com/x", "file:///etc/passwd", "/docs/",
    "http://localhost:8000/", "http://127.1/", "http://[::1]/", "http://2130706433/", "https://user:word@example.com/", `${origin}/docs/`,
    `https://example.com/${"x".repeat(2048)}`]) {
    assert.notEqual(await give(address), 0, address);
  }
  assert.equal(await offer(), null);
  assert.equal(await give("https://example.com/<img src=x>?a=\"b#c"), 0);
  const [whole] = givenAddresses;
  assert.equal(await offer(), whole);
  assert.equal(await page.locator("#href-offer a").textContent(), "Open example.com in a new tab ↗");
  assert.equal((await page.locator("#href-offer span").textContent()).trim(), whole);
  assert.equal(await page.locator("#href-offer img").count(), 0);
  await page.keyboard.press("Enter");
  assert.equal(await offer(), whole, "an Enter meant for the program does nothing");
  await page.locator("#href-offer a").click();
  assert.equal(await offer(), whole, "nor does a click before half a second without a press");
  assert.equal(page.context().pages().length, tabs);
  await delay(700);
  await page.locator("#href-offer").getByRole("button", { name: "Dismiss" }).click();
  assert.equal(await offer(), null);
  assert.equal(await give("https://example.com/"), 0);
  await page.keyboard.press("a");
  assert.equal(await offer(), null, "typing on declines");
}

await browserTest("perimeter, http@0", { image: "system", timeout: 900_000, launch,
  server: { fixtures: { "perimeter-guest.c": "test/fixtures/perimeter-guest.c" } } }, async ({ name, server, open }) => {
  devtools = name === "chromium" ? await devtoolsRecorder() : null;
  const origin = server.origin;
  let recorded;
  const files = Object.fromEntries([["/home/dolly/hostile.html", hostileDocument],
    ...Object.entries(recipes).map(([name, text]) => [`/home/dolly/${name}`, text])]);
  const image = await workbench(hostManifests.map(({ name }) => name),
    ["html", "amy", "libdolly-gpu", "libdolly-audio", "libdolly-touch", "stack-wrap"], { files });
  const { page } = await open({ ...image, async setup(page) {
    await page.context().addCookies([{ name: "page", value: "page-cookie", url: origin }]);
    // gpu@0's errors, the guest's shader text among them, reach the page's console as text.
    page.on("console", message => { if (message.text().startsWith("Dolly GPU")) console.log(`    ${message.text().slice(0, 300)}`); });
    recorded = await record(page);
    await routeAttributes(page, { links: { about: { href: "docs/", text: "The page's own link" } } });
    await image.setup(page);
  } });
  assert.deepEqual((await page.evaluate(() => __dolly.hostModules)).toSorted(),
    hostManifests.map(({ name, version }) => `${name}@${version}`).toSorted());
  await hostileGuest("(b) the site, system with every module", page, "__dolly", origin, recorded, {
    http: true, allowed: ["/leak/", "/curl/", "/source/"], offered: givenAddresses,
    directories: [`${silent.origin}/leak/${marker}/`, `${answering.origin}/leak/${marker}/`],
    async extra(submit, page) {
      await hostileLinks(submit, page, origin); // Before the builds, whose panel covers the note.
      for (const target of [`${silent.origin}/curl/silent`, `${answering.origin}/curl/answering`, `${answering.origin}/curl/redirect`]) {
        await submit(`curl -sSL ${target} > /dev/null`);
      }
      // A header the browser preflights (the listeners refuse it) and one it never sends.
      await submit(`curl -sS -H 'Authorization: Bearer ${marker}' ${answering.origin}/curl/authorization > /dev/null`);
      await submit(`curl -sS -H 'Cookie: guest=${marker}' ${answering.origin}/curl/cookie > /dev/null`);
      assert.ok(silent.arrived.some(({ line }) => line === "GET /curl/silent"), "curl's request through http@0");
      const shown = submit("html /home/dolly/hostile.html");
      shown.catch(() => {}); // A failing test closes the page under it.
      await page.frameLocator("#html-popup iframe").locator("body").waitFor();
      await page.locator("#html-popup").getByRole("button", { name: "Close" }).click();
      await shown;
      // build@0: each recipe POSTed as a guest's request; a refused one is answered 400.
      for (const name of Object.keys(recipes)) {
        await submit(`curl -sS --data-binary @/home/dolly/${name} https://build.dolly.invalid/v1/builds > /tmp/${name}.log`);
      }
      assert.ok(silent.arrived.some(({ line }) => line === "GET /source/x"), "the build's SOURCE row through the policy");
      await guestProgram(submit, page, origin);
    },
  });
});

await browserTest("perimeter", { image: "default", timeout: 600_000, server: { handle }, launch }, async ({ name, browser, server, open }) => {
  devtools = name === "chromium" ? await devtoolsRecorder() : null;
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
await closeListeners();
