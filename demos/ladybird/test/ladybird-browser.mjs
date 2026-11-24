// Ladybird installed into a default session loads a page of this test's server: the RequestServer
// thread fetches it, its style sheet and its pictures through the HTTP broker, the ImageDecoder thread
// decodes its pictures, WebContent's lays the page out. --headless=text prints its text once it has
// loaded; a script's objects survive a collection at every allocation; --headless=screenshot paints
// the page into a PNG, which has its boxes and pictures in their colours. The page is the one NetSurf
// draws (demos/gtk-apps), so the two can be set side by side. Installed after it, gtk-runtime changes
// none of that.
// Usage: [DOLLY_BROWSER=firefox] node demos/ladybird/test/ladybird-browser.mjs
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { acceptDownload, demoTest } from "../../browser.mjs";

const requests = [];
async function serveFixtures(request, response, path, headers) {
  const [, name, kind] = path.match(/^\/fixture\/netsurf\/([a-z]+\.(html|css|png|jpg))$/) ?? [];
  if (!name) return false;
  requests.push(`${request.method} ${name}`);
  response.writeHead(200, { ...headers, "content-type": { html: "text/html", css: "text/css", png: "image/png", jpg: "image/jpeg" }[kind] });
  response.end(await readFile(new URL(`../../wine/test/fixtures/netsurf/${name}`, import.meta.url)));
  return true;
}

// The page's two boxes, its PNG and its JPEG, each a colour of its own over the white page, and its
// link's box, which the link's text covers in part.
const colours = { blue: [[0x20, 0x40, 0xc0], 200 * 60], orange: [[0xf0, 0x80, 0x20], 200 * 60],
  png: [[0, 160, 64], 120 * 80], jpeg: [[0xd0, 0x20, 0x20], 120 * 80], link: [[0xff, 0xe0, 0x60], 300 * 40] };

for (const browser of browsers) await demoTest("ladybird", { image: "default", timeout: 1_200_000, browser, server: { handle: serveFixtures } }, async ({ open, server }) => {
  requests.length = 0;
  const { page, run, submit, text } = await open({ policy: { rules: [
    { origin: server.origin, pathPrefix: "/fixture/netsurf/", methods: ["GET"] }] } });
  await run("amy install ladybird > /tmp/amy-ladybird 2>&1");
  const url = `${server.origin}/fixture/netsurf/page.html`;
  let started = performance.now();
  await run(`ladybird --headless=text ${url} > /tmp/page.txt 2>/tmp/ladybird.err`);
  console.log(`ladybird: ${browser} loaded the page in ${((performance.now() - started) / 1000).toFixed(1)}s`);
  await run("grep -q 'NetSurf fetched this through libcurl' /tmp/page.txt");
  assert.deepEqual([...new Set(requests)].sort(), ["GET green.png", "GET page.html", "GET red.jpg", "GET style.css"]);

  // A script's objects survive a collection at every allocation: the pointers WebAssembly locals hold
  // are on the stack LibGC scans (wasm-opt --spill-pointers), as in ladybird-js.
  await run(`printf '%s\\n' '<!DOCTYPE html><body><script>let a = []; for (let i = 0; i < 300; i++) a.push({ v: i, s: "x" + i }); document.body.textContent = "sum " + a.reduce((s, o) => s + o.v, 0) + " " + a[299].s;</script>' > /tmp/gc.html`);
  await run(`ladybird -g --headless=text file:///tmp/gc.html 2>>/tmp/ladybird.err | grep -q '^sum 44850 x299'`);

  started = performance.now();
  await run(`ladybird --headless=screenshot --screenshot-delay=10 --screenshot-path=/tmp/page.png ${url} > /tmp/shot.txt 2>>/tmp/ladybird.err`);
  console.log(`ladybird: ${browser} wrote the screenshot in ${((performance.now() - started) / 1000).toFixed(1)}s`);
  const download = await acceptDownload(page, () => submit("download /tmp/page.png"));
  const png = [...await readFile(await download.path())];
  const counts = await page.evaluate(async ([png, colours]) => {
    const image = await createImageBitmap(new Blob([new Uint8Array(png)], { type: "image/png" }));
    const context = new OffscreenCanvas(image.width, image.height).getContext("2d");
    context.drawImage(image, 0, 0);
    const data = context.getImageData(0, 0, image.width, image.height).data;
    return Object.fromEntries(Object.entries(colours).map(([name, [[r, g, b]]]) => {
      let count = 0;
      for (let i = 0; i < data.length; i += 4) {
        if (Math.abs(data[i] - r) <= 2 && Math.abs(data[i + 1] - g) <= 2 && Math.abs(data[i + 2] - b) <= 2) count++;
      }
      return [name, count];
    }));
  }, [png, colours]);
  for (const [name, [, area]] of Object.entries(colours)) {
    const low = name === "link" ? area * 0.8 : area;
    assert.ok(counts[name] >= low && counts[name] <= area, `${name}: ${counts[name]} pixels where the page has ${area}\n${await text()}`);
  }

  // gtk-runtime installed after it, with its fontconfig file in place of the same one: the page still loads.
  await run("amy install gtk-runtime > /tmp/amy-gtk-runtime 2>&1");
  await run(`ladybird --headless=text ${url} 2>>/tmp/ladybird.err | grep -q 'NetSurf fetched this through libcurl'`);
});
