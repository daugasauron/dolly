// A site replaced under people who were there: a server that says nothing of how long its files keep lets a browser use
// them for days unasked, and still no page runs files of two versions. The first page after the change is the old one,
// a failure it says, or the new one; a reload is the new one, with its own skills, and what was saved opens.
// Usage, after `npm run build`: [DOLLY_BROWSER=chromium|firefox] node demos/company/test/upgrade-browser.mjs [EXAMPLE]
import assert from "node:assert/strict";
import { cp, mkdtemp, readdir, readFile, rename, rm, stat, writeFile } from "node:fs/promises";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { extname, join, resolve } from "node:path";
import { chromium, firefox } from "playwright-core";
import { isolationHeaders, mimeTypes } from "../../../scripts/serve.mjs";
import { versionFolder } from "../../../scripts/site-version.mjs";
import { browsers } from "../../browsers.mjs";

const example = process.argv[2] ?? "support", site = resolve(import.meta.dirname, "..", example, example);
const folder = (await readdir(site).catch(() => [])).find(name => versionFolder.test(name));
if (!folder) {
  console.log(`skipped: needs ${example}'s site, from npm install and npm run build`);
  process.exit(77);
}
const work = await mkdtemp(join(tmpdir(), "dolly-upgrade-")), aged = new Date(Date.now() - 30 * 86_400_000).toUTCString();
// Another version of the site: the same files in a folder of another name.
const later = join(work, "later"), laterFolder = "f".repeat(16);
await cp(site, later, { recursive: true });
await rename(join(later, folder), join(later, laterFolder));
await writeFile(join(later, "index.html"), (await readFile(join(site, "index.html"), "utf8")).replaceAll(folder, laterFolder));

let served = site, asked = [];
const server = createServer(async (request, response) => {
  const path = decodeURIComponent(new URL(request.url, "http://x").pathname);
  asked.push(path);
  if (path === "/me") return response.writeHead(200, { "content-type": "application/json", "cache-control": "no-store" }).end('{"person":"Ada","email":"ada@corp.example"}');
  const file = join(served, path === "/" ? "index.html" : path), found = await stat(file).catch(() => null);
  if (!found?.isFile()) return response.writeHead(404, { ...isolationHeaders, "cache-control": "no-store" }).end();
  response.writeHead(200, { ...isolationHeaders, "content-type": mimeTypes.get(extname(file)) ?? "application/octet-stream", "last-modified": aged }).end(await readFile(file));
});
await new Promise(done => server.listen(0, "127.0.0.1", done));
const address = `http://127.0.0.1:${server.address().port}/`;

try {
  for (const browserName of browsers) {
    served = site;
    const options = { headless: true, viewport: { width: 1280, height: 830 } }, profile = join(work, browserName);
    const context = await (browserName === "firefox" ? firefox.launchPersistentContext(profile, options)
      : chromium.launchPersistentContext(profile, { ...options, channel: "chrome", args: ["--no-sandbox", "--disable-gpu", "--enable-unsafe-webgpu"] }));
    try {
      let page;
      // Opens the site and resolves to what the page says and the folders its code came from.
      const settled = async () => {
        await page.waitForFunction(() => /Not saved yet|Opened|did not/.test(document.querySelector("#status")?.textContent), null, { timeout: 180_000 });
        return page.evaluate(() => ({ says: document.querySelector("#status").textContent,
          folders: [...new Set(performance.getEntriesByType("resource").map(({ name }) => /\/([0-9a-f]{16})\//.exec(name)?.[1]).filter(Boolean))],
          beside: performance.getEntriesByType("resource").map(({ name }) => new URL(name).pathname).filter(path => /^\/(?:dolly|image\/(?!dist\/packs\/)|main\.mjs)/.test(path)) }));
      };
      const open = async () => {
        await page?.close();
        page = await context.newPage();
        await page.goto(address);
        return settled();
      };
      const before = await open();
      assert.match(before.says, /Not saved yet/);
      assert.deepEqual([before.folders, before.beside], [[folder], []]);
      await page.locator("#save").click();
      await page.waitForFunction(() => /^Saved at/.test(document.querySelector("#status").textContent), null, { timeout: 180_000 });

      served = later;
      const first = await open();
      assert.equal(first.folders.length, 1, `two versions in one page: ${first.folders}`);
      asked = [];
      await page.reload();
      const reloaded = await settled();
      assert.deepEqual([reloaded.folders, reloaded.beside], [[laterFolder], []]);
      assert.match(reloaded.says, /Opened what you saved/);
      for (const path of ["/skills.json", "/skills/sandbox/SKILL.md", "/models.json"]) assert.ok(asked.includes(path), `${path} was the last version's`);
      console.log(`${example} replaced under a visitor: ${browserName}: passed; the first page said "${first.says}"`);
    } finally {
      await context.close();
    }
  }
} finally {
  server.close();
  server.closeAllConnections();
  await rm(work, { recursive: true, force: true, maxRetries: 5 });
}
