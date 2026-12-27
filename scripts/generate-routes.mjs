#!/usr/bin/env node
// Writes the generated pages at their served paths in SITE (default: this
// checkout): the menu index.html (from menu.html), the licences page, the
// changelog (from CHANGELOG.md), a terminal.html page per route, the Dollyfile
// views, the package index amy-index.txt, and dist/'s registry and recipe rows.
// Any static file server can then serve the checkout. usage: generate-routes.mjs [SITE]

import { createHash } from "node:crypto";
import { mkdir, readFile, rm, writeFile } from "node:fs/promises";
import { dirname, relative, resolve } from "node:path";

import {
  discoverImageDefinitions,
  inspectStaticSources,
  selectImageDefinitions,
  imageRegistryJson,
} from "./image-definitions.mjs";
import { createDollyfileGraphLoader } from "./dollyfile-graph.mjs";
import { escapeHtml, renderDollyfilePage } from "./render-dollyfile-view.mjs";
import { imageDescriptions, menuBody, menuGroup, opens, pageRoutes, recordsAttribute, routeRecords } from "./image-menu.mjs";
import { bundleProcessWorker } from "./bundle-process-worker.mjs";
import { hostManifests } from "../host/manifests.mjs";
import { hostRequirement } from "../host/requirements.mjs";
import { imageCredits, renderCredits, renderLicencesPage, upstreamInventory } from "./upstreams.mjs";
import { renderChangelogPage } from "./changelog.mjs";
import { amyIndex, catalogJson, keptCatalog } from "./image-directory.mjs";
import { recipeRows } from "../site/dollyfile-view.mjs";

const projectDir = resolve(import.meta.dirname, "..");
const site = resolve(process.argv[2] ?? projectDir);
await bundleProcessWorker(projectDir);
const loadGraph = createDollyfileGraphLoader(projectDir);
const template = await readFile(resolve(projectDir, "terminal.html"), "utf8");
// The modules a route imports first (site/route.mjs imports site/site.mjs), as
// static imports name them: fetched together, not a round trip a level.
async function moduleGraph(entry) {
  const seen = new Set(), queue = [entry];
  while (queue.length) {
    const path = queue.shift();
    if (seen.has(path)) continue;
    seen.add(path);
    const text = await readFile(resolve(projectDir, path), "utf8");
    for (const [, specifier] of text.matchAll(/^\s*(?:import|export)\b(?:[^;'"`]*?\bfrom)?\s*["']([^"']+\.mjs)["']/gm))
      queue.push(relative(projectDir, resolve(projectDir, dirname(path), specifier)));
  }
  return [...seen];
}
const preloads = paths => paths.map(path => `<link rel="modulepreload" href="{{DOLLY_BASE}}${path}">`).join("\n    ");
const siteGraph = await moduleGraph("site/site.mjs"), isolationGraph = await moduleGraph("site/isolation.mjs");
// An image's own page also loads the providers of the modules it declares and of their
// dependencies, and starts the runtime Worker (page/browser.mjs), whose fetches of the same files
// the browser's cache then answers.
const providerGraphs = new Map(await Promise.all(hostManifests.map(async ({ name, host }) =>
  [name, await moduleGraph(`host/${name}/${host}`)])));
const runtimeWorkerGraph = await moduleGraph("dist/dolly-runtime-worker.mjs");
function imagePreloads({ hostRequirements }) {
  const names = new Set(hostRequirements.map(value => hostRequirement(value).name));
  for (const name of names) {
    for (const value of hostManifests.find(manifest => manifest.name === name)?.dependencies ?? []) names.add(hostRequirement(value).name);
  }
  return preloads([...new Set([...siteGraph, ...[...names].flatMap(name => providerGraphs.get(name) ?? []), ...runtimeWorkerGraph, ...isolationGraph])]);
}
// A build of a few images (DOLLY_BUILD_IMAGES) staged only their closure's sources: it registers
// that closure again and keeps every other image this checkout's catalog had.
const discovered = await discoverImageDefinitions(projectDir);
const selected = await selectImageDefinitions(discovered);
const previous = selected.length < discovered.length && site === projectDir
  ? await readFile(resolve(site, "dist/dolly-images.json"), "utf8").then(JSON.parse, () => undefined)
  : undefined;
const catalog = keptCatalog(previous,
  JSON.parse(await imageRegistryJson(projectDir, selected, await inspectStaticSources(projectDir, selected))),
  discovered.map(({ image }) => image));
const registered = new Set(catalog.images.map(({ image }) => image));
const definitions = discovered.filter(({ image }) => registered.has(image));
// The menu starts with default, else with the first image a build of a few names (its closure's own
// menu, which serve-checkout.mjs serves).
const primaryImage = definitions.find(({ image }) => image === "default")?.image ??
  process.env.DOLLY_BUILD_IMAGES?.split(",")[0].trim() ?? definitions[0].image;
const graphs = await Promise.all(definitions.map(async (definition) => ({
  definition,
  graph: await loadGraph(definition.filename),
})));
const openable = new Set(definitions.filter(({ parsed }) => opens(parsed)).map(({ image }) => image));
// A name that no longer opens, such as an application renamed to its package, keeps no page.
await Promise.all(definitions.filter(({ image }) => !openable.has(image))
  .map(({ image }) => rm(resolve(site, image, "index.html"), { force: true })));
await mkdir(resolve(site, "dist"), { recursive: true });
await writeFile(resolve(site, "dist/dolly-images.json"), catalogJson(catalog.images, catalog.staticSources));
const records = new Map(catalog.images.map(record => [record.image, record]));
const descriptions = await imageDescriptions(projectDir, definitions);
const described = definitions.map(({ image, parsed }) => ({ image, description: descriptions.get(image), parsed }));
const groups = [["application", "Applications"], ["package", "Packages"], ["toolchain", "Toolchains"]]
  .map(([role, heading]) => [heading, described.filter(({ parsed }) => parsed.role === role)])
  .filter(([, images]) => images.length).map(([heading, images]) => menuGroup(heading, images));
const menu = (await readFile(resolve(projectDir, "menu.html"), "utf8")).replaceAll("{{DOLLY_PRIMARY}}", primaryImage);
await writeFile(resolve(site, "index.html"),
  menu.replace(/<tbody>[\s\S]*?<\/tbody>/, () => `<tbody>\n${menuBody(groups)}\n</tbody>`));
await mkdir(resolve(site, "licences"), { recursive: true });
await writeFile(resolve(site, "licences/index.html"),
  renderLicencesPage(menu, await upstreamInventory(projectDir, definitions)));
await mkdir(resolve(site, "changelog"), { recursive: true });
await writeFile(resolve(site, "changelog/index.html"),
  renderChangelogPage(menu, await readFile(resolve(projectDir, "CHANGELOG.md"), "utf8")));
// A package's row ends with the desktop entries its recipe keeps (FILE
// /usr/share/applications/NAME.desktop), after a tab: the applications it
// brings, which amy applications lists. Most rows have none and no tab.
const applications = ({ files }) => files.map(({ path }) => /^\/usr\/share\/applications\/([^/]+\.desktop)$/.exec(path)?.[1]).filter(Boolean);
await writeFile(resolve(site, "amy-index.txt"), amyIndex(definitions.filter(({ parsed }) => parsed.role === "package")
  .map(({ image, filename, source }) => ({ image, dollyfile: filename, sha256: createHash("sha256").update(source).digest("hex") })),
  new Map(definitions.map(({ image, parsed }) => [image, descriptions.get(image) +
    (applications(parsed).length ? `\t${applications(parsed).join(" ")}` : "")]))));
// What the engine executes for each recipe (its recipe.rows), by the recipe's SHA-256: a host
// rebuilds a catalog image from them without a parser of its own.
await mkdir(resolve(site, "dist/rows"), { recursive: true });
await Promise.all(definitions.map(({ source, parsed }) => {
  const sha256 = createHash("sha256").update(source).digest("hex");
  return writeFile(resolve(site, `dist/rows/${sha256}.rows`), recipeRows(parsed, sha256));
}));
// The links out of the site's pages that href@0 offers by name (site/links.json), on the page of
// an image that declares the module.
const linksAttribute = ` data-links="${escapeHtml(JSON.stringify(JSON.parse(await readFile(resolve(projectDir, "site/links.json"), "utf8"))))}"`;
// Images whose page asks before it is left with work no save holds (site/route.mjs): people keep a day in them.
const askBeforeLeaving = new Set(["workspace"]);
const routes = pageRoutes(definitions.map(({ image }) => ({ image, openable: openable.has(image) })), primaryImage);
const credits = await imageCredits(projectDir, definitions,
  new Map(graphs.map(({ definition, graph }) => [definition.image, graph.artifacts.map(reference => reference.image)])));
for (const route of routes) {
  const output = resolve(site, route.path);
  // An image's own page carries its records (page/images.mjs): it starts the image without the catalog.
  const record = route.mode === "snapshot" && !route.loadSession && records.get(route.image);
  await mkdir(dirname(output), { recursive: true });
  await writeFile(output, template
    .replaceAll("{{DOLLY_PRELOAD}}", record ? imagePreloads(record) : preloads(siteGraph))
    .replaceAll("{{DOLLY_BASE}}", "../".repeat(route.path.split("/").length - 1))
    .replaceAll("{{DOLLY_IMAGE}}", route.image)
    .replaceAll("{{DOLLY_MODE}}", route.mode)
    .replaceAll("{{DOLLY_LOAD_SESSION}}", String(route.loadSession ?? false))
    .replaceAll("{{DOLLY_IMAGE_RECORDS}}", record ? recordsAttribute(routeRecords(record, records)) : "")
    .replaceAll("{{DOLLY_LINKS}}", record && record.hostRequirements.includes("href@0") ? linksAttribute : "")
    .replaceAll("{{DOLLY_ASK}}", askBeforeLeaving.has(route.image) ? " data-ask-before-leaving" : "")
    .replaceAll("{{DOLLY_CREDITS}}", renderCredits(credits.get(route.image) ?? [])));
}

const graphPages = graphs.map(({ definition, graph }) =>
  ({ path: `view/${definition.image}/index.html`, record: graph.root, graph }));
await rm(resolve(site, "view"), { recursive: true, force: true });
for (const page of graphPages) {
  const output = resolve(site, page.path);
  await mkdir(dirname(output), { recursive: true });
  await writeFile(output, renderDollyfilePage(page.record, page.graph));
}

console.log(`dolly: generated ${routes.length + graphPages.length} static routes`);
if (selected.length < discovered.length) {
  console.log(`dolly: dist registers ${definitions.length} images, the ${selected.length} of ` +
    `${process.env.DOLLY_BUILD_IMAGES}'s closure again and ${definitions.length - selected.length} kept`);
}
