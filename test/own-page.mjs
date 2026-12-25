// A demo's own page (demos/IMAGE/public/) as a release holds it: PROJECT's code and images with DEMOS/IMAGE/public/ packaged
// at /IMAGE/. Every file of it is there, it carries the image's records, and in BROWSER it starts the image.
import assert from "node:assert/strict";
import { copyFile, mkdir, mkdtemp, readdir, readFile, rm, symlink } from "node:fs/promises";
import { tmpdir } from "node:os";
import { resolve } from "node:path";
import { pathToFileURL } from "node:url";
import { startSiteServer } from "../scripts/accept-release.mjs";
import { ownPages } from "../scripts/package-domain.mjs";
import { verifyPageRecords } from "../scripts/site-release.mjs";

export async function openOwnPage(browser, project, image, demos = resolve(project, "demos")) {
  const site = await mkdtemp(resolve(tmpdir(), "dolly-own-page-")), folder = resolve(demos, image, "public");
  let server;
  try {
    for (const part of ["dist", "host", "page", "site"]) await symlink(resolve(project, part), resolve(site, part));
    await mkdir(resolve(site, image));
    await copyFile(resolve(project, image, "index.html"), resolve(site, image, "index.html"));
    await ownPages(site, [image], pathToFileURL(`${demos}/`));
    await verifyPageRecords(site, await readFile(resolve(project, "dist/dolly-images.json"), "utf8"));
    for (const entry of await readdir(folder, { recursive: true, withFileTypes: true })) {
      const file = resolve(entry.parentPath, entry.name).slice(folder.length + 1);
      if (entry.isFile() && file !== "index.html") assert.deepEqual(await readFile(resolve(site, image, file)), await readFile(resolve(folder, file)), file);
    }
    server = await startSiteServer(site);
    const page = await browser.newPage(), wrong = [];
    page.on("response", response => { if (response.status() >= 400) wrong.push(`${response.status()} ${new URL(response.url()).pathname}`); });
    page.on("console", message => { if (/Content.Security.Policy/i.test(message.text())) wrong.push(message.text()); });
    await page.goto(`${server.origin}/${image}/`);
    await page.waitForFunction(() => ["ready", "failed"].includes(document.documentElement.dataset.dollyStatus), null, { timeout: 120_000 });
    assert.equal(await page.evaluate(() => document.documentElement.dataset.dollyStatus), "ready", image);
    assert.deepEqual(wrong, [], image);
    await page.close();
  } finally {
    await server?.close();
    await rm(site, { recursive: true, force: true });
  }
}
