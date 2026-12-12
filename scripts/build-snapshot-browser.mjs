#!/usr/bin/env node
// Builds one image in headless Chrome, streaming its build log to stdout, and
// writes the snapshot to OUTPUT (new, inside dist/) and its dependency inputs
// to OUTPUT.inputs.json. The persistent profile and a port derived from its
// path keep one origin, so the published images it read are reused from the
// profile's image cache. --unpackaged hides packaged snapshots: every
// dependency must be rebuilt, since a build never takes an image another build
// left in that cache (site/image-build.mjs).
// DOLLY_BUILD_CLOCK_SHIFT moves the build's wall clock by that many milliseconds,
// as a build on another day sees it: every script served first moves Date.now,
// which the kernel's clock and each process's read.
// usage: build-snapshot-browser.mjs IMAGE OUTPUT [--unpackaged]
// env: DOLLY_BROWSER_PROFILE (.cache/snapshot-browser-profile), DOLLY_BUILD_CLOCK_SHIFT (0)
import { createHash } from "node:crypto";
import { writeFile } from "node:fs/promises";
import { resolve, sep } from "node:path";
import { parseArgs } from "node:util";
import { chromium } from "playwright-core";

import { createDollyfileGraphLoader } from "./dollyfile-graph.mjs";
import { discoverImageDefinitions, selectImageDefinitions } from "./image-definitions.mjs";
import { buildImageInPage, savePageSnapshot } from "./page-image-build.mjs";
import { startCheckoutServer } from "./serve-checkout.mjs";
import catalog from "../dist/dolly-images.json" with { type: "json" };
import { sitePath } from "../page/static-asset.mjs";

const projectDir = resolve(import.meta.dirname, "..");
const { positionals: [image, outputArgument], values: { unpackaged } } = parseArgs({
  allowPositionals: true, options: { unpackaged: { type: "boolean" } },
});
const definition = catalog.images.find(candidate => candidate.image === image);
if (!definition || !outputArgument) {
  throw new Error("usage: build-snapshot-browser.mjs IMAGE OUTPUT [--unpackaged]");
}
const output = resolve(outputArgument);
if (!output.startsWith(resolve(projectDir, "dist") + sep)) throw new Error("OUTPUT must be inside dist/");
const profile = resolve(process.env.DOLLY_BROWSER_PROFILE ?? resolve(projectDir, ".cache/snapshot-browser-profile"));
// One port per profile, so its origin and the cache the profile holds for it stay; below the
// kernel's ephemeral ports (32768 on), which any outgoing connection may hold when the build listens.
const port = 20_000 + Number.parseInt(createHash("sha256").update(profile).digest("hex").slice(0, 8), 16) % 12_768;
const graph = await createDollyfileGraphLoader(projectDir)(definition.dollyfile);
// Recipes' explicit upstream URLs are the only network the build may use.
const rules = graph.records.flatMap(record => record.sources.filter(source => sitePath(source.location) === null))
  .map(source => ({ origin: new URL(source.location).origin, path: new URL(source.location).pathname, methods: ["GET"] }));

async function handle(request, response, path, headers) {
  if (!unpackaged || !/^\/dist\/(?:packs\/|dolly-.+-system-snapshot\.json$)/.test(path)) return false;
  response.writeHead(404, headers).end();
  return true;
}

const clockShift = Number(process.env.DOLLY_BUILD_CLOCK_SHIFT ?? 0);
if (!Number.isSafeInteger(clockShift)) throw new Error("DOLLY_BUILD_CLOCK_SHIFT is a number of milliseconds");
const scriptPrefix = clockShift === 0 ? "" :
  `{ const now = Date.now; if (!now.shifted) Date.now = Object.assign(() => now() + ${clockShift}, { shifted: true }); }\n`;
const server = await startCheckoutServer(projectDir, null, { port, handle, scriptPrefix });
let context;
try {
  console.log(`dolly: building ${image} in Chrome at ${server.origin} with profile ${profile}`);
  context = await chromium.launchPersistentContext(profile, {
    channel: "chrome", headless: true, args: ["--no-sandbox", "--disable-gpu"],
  });
  const page = context.pages()[0] ?? await context.newPage();
  page.on("console", message => { if (message.type() === "error") process.stdout.write(`console: ${message.text()}\n`); });
  await page.exposeFunction("dollyBuildLog", text => void process.stdout.write(text));
  await page.goto(`${server.origin}/__dolly_build_page`);
  const { inputs, dependenciesBuilt } = await page.evaluate(
    `(${buildImageInPage})(location.origin + "/", location.origin + "/", ${JSON.stringify(image)}, undefined, undefined, ` +
    `undefined, ${JSON.stringify({ rules })})`);
  const saved = await savePageSnapshot(page, output);
  const dependencies = (await selectImageDefinitions(await discoverImageDefinitions(projectDir), image)).length - 1;
  if (unpackaged && dependenciesBuilt !== dependencies) throw new Error(`${image} did not rebuild every dependency`);
  await writeFile(`${output}.inputs.json`, JSON.stringify(inputs), { flag: "wx" });
  console.log(`dolly: exported ${saved} byte ${image} snapshot`);
} finally {
  await context?.close();
  await server.close();
}
