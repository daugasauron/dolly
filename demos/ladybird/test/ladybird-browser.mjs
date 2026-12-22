// Ladybird installed into a default session loads a page of this test's server: the RequestServer
// thread fetches it, its style sheet and its pictures through the HTTP broker, the ImageDecoder thread
// decodes its pictures, WebContent's lays the page out. --headless=text prints its text once it has
// loaded; a script's objects survive a collection at every allocation. Installed after it, gtk-runtime
// changes none of that. What it draws: ladybird-app-browser.mjs.
// Usage: [DOLLY_BROWSER=firefox] node demos/ladybird/test/ladybird-browser.mjs
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";

const requests = [];
async function serveFixtures(request, response, path, headers) {
  const [, name, kind] = path.match(/^\/fixture\/netsurf\/([a-z]+\.(html|css|png|jpg))$/) ?? [];
  if (!name) return false;
  requests.push(`${request.method} ${name}`);
  response.writeHead(200, { ...headers, "content-type": { html: "text/html", css: "text/css", png: "image/png", jpg: "image/jpeg" }[kind] });
  response.end(await readFile(new URL(`../../wine/test/fixtures/netsurf/${name}`, import.meta.url)));
  return true;
}

for (const browser of browsers) await demoTest("ladybird", { image: "default", timeout: 1_200_000, browser, server: { handle: serveFixtures } }, async ({ open, server }) => {
  requests.length = 0;
  const { run } = await open({ policy: { rules: [
    { origin: server.origin, pathPrefix: "/fixture/netsurf/", methods: ["GET"] }] } });
  await run("amy install ladybird > /tmp/amy-ladybird 2>&1");
  const url = `${server.origin}/fixture/netsurf/page.html`;
  await run(`ladybird --headless=text ${url} > /tmp/page.txt 2>/tmp/ladybird.err`);
  await run("grep -q 'NetSurf fetched this through libcurl' /tmp/page.txt");
  assert.deepEqual([...new Set(requests)].sort(), ["GET green.png", "GET page.html", "GET red.jpg", "GET style.css"]);

  // A script's objects survive a collection at every allocation: the pointers WebAssembly locals hold
  // are on the stack LibGC scans (wasm-opt --spill-pointers), as in ladybird-js.
  await run(`printf '%s\\n' '<!DOCTYPE html><body><script>let a = []; for (let i = 0; i < 300; i++) a.push({ v: i, s: "x" + i }); document.body.textContent = "sum " + a.reduce((s, o) => s + o.v, 0) + " " + a[299].s;</script>' > /tmp/gc.html`);
  await run(`ladybird -g --headless=text file:///tmp/gc.html 2>>/tmp/ladybird.err | grep -q '^sum 44850 x299'`);

  // gtk-runtime installed after it, with its fontconfig file in place of the same one: the page still loads.
  await run("amy install gtk-runtime > /tmp/amy-gtk-runtime 2>&1");
  await run(`ladybird --headless=text ${url} 2>>/tmp/ladybird.err | grep -q 'NetSurf fetched this through libcurl'`);
});
