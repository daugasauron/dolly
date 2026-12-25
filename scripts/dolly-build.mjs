#!/usr/bin/env node
// An npm user's image: builds a Dollyfile that INSTALLs installed packages, or starts
// FROM an installed image, in a browser with that browser's Dolly runtime, into a
// site a static host serves as it lies (docs/npm.md).
//   npx @daugasauron/dolly-build init NAME [PACKAGE…]   makes the folder NAME, a project of its own: package.json,
//                                          Dollyfile-NAME, public/ (the page) and a CI workflow. In a folder whose
//                                          package.json names dolly-build already, it writes them there
//   npx dolly-build add NAME [PACKAGE…]    adds INSTALL rows to Dollyfile-NAME, and writes every row's installed pin
// With --model PROVIDER, repeated for more, either writes the HTTP rows of a public model provider; without it
// neither does: they let the sandbox send anything there, with anyone's key.
//   npx dolly-build start Dollyfile-NAME OUT [PORT]   (npm start) builds OUT, serves it on 127.0.0.1, port 8080, and
//                                          builds it again when the recipe or a file of public/ changes
//   npx dolly-build serve OUT [PORT]       OUT on 127.0.0.1, port 8080
//   npx dolly-build check OUT [--ask QUESTION]   (npm run check) opens OUT in a browser; ends with 0 if the sandbox started,
//                                          and with QUESTION if its agent answered it
//   npx dolly-build Dollyfile-NAME OUT [--browser chrome|chromium|firefox] [--no-browser-sandbox]
// init and add install with the project's package manager what they name and lack.
// OUT is the files of public/, workspace.json, agent.json and skills.json listing public/workspace/,
// public/agent/ and public/skills/, coi-serviceworker.js for hosts without isolation headers, and a folder
// named by the digest of what it holds (site-version.mjs): the page's scripts, the runtime
// (dolly/), the host modules the image declares (dolly-host-NAME/), and image/, the image's
// directory as an image package lays it out (catalog, metadata, recipes,
// amy-index.txt, index.mjs), whose packs are in image/dist/packs/ beside the page. It runs in the directory whose node_modules/@daugasauron/
// holds the runtime, the image and package directories and the host module packages
// (pnpm links there what it keeps elsewhere); the runtime runs only in the browser.
import { copyFile, cp, link, mkdir, mkdtemp, readdir, readFile, realpath, rename, rm, stat, writeFile } from "node:fs/promises";
import { createHash } from "node:crypto";
import { spawn, spawnSync } from "node:child_process";
import { createReadStream, existsSync, readFileSync } from "node:fs";
import { createServer } from "node:http";
import { basename, dirname, extname, join, relative, resolve, sep } from "node:path";
import { Readable } from "node:stream";
import { pathToFileURL } from "node:url";
import { parseArgs } from "node:util";
import { chromium, firefox } from "playwright-core";
import { amyIndex, catalogJson, catalogRecord, heldPackages, indexDescriptions, indexSource, metadataJson, snapshotMetadata } from "./image-directory.mjs";
import { npmPackageName } from "./npm-names.mjs";
import { terminalPackage } from "../host/display/terminal.mjs";
import { buildImageInPage, savePageSnapshot } from "./page-image-build.mjs";
import { isolationHeaders, mimeTypes } from "./serve.mjs";
import { readLargeFile } from "./sha256.mjs";
import { packsPath, siteVersion, versionFolder } from "./site-version.mjs";
import { ensureSnapshotPacks } from "./share-pages-snapshots.mjs";
import { verifySnapshotIdentity } from "./snapshot-identity.mjs";
import { decodeSystemSnapshot } from "./system-snapshot-format.mjs";
import { readWasmInterface } from "./wasm-interface.mjs";
import { loadRecipeGraph } from "../site/dollyfile-graph.mjs";
import { imageFileName, inspectDollyfile, recipeFileName } from "../site/dollyfile-view.mjs";
import { imageInputs } from "../page/image-inputs.mjs";
import { validName } from "../page/image-names.mjs";
import { siteReference, sitePath } from "../page/static-asset.mjs";

// A build reaches the network through Node (relay below), and through the proxy the
// environment names, as a CI runner's often does, which Node's fetch takes only with
// NODE_USE_ENV_PROXY set: dolly-build runs itself again with it.
if (["HTTPS_PROXY", "https_proxy", "HTTP_PROXY", "http_proxy"].some(name => process.env[name]) && !process.env.NODE_USE_ENV_PROXY) {
  const { status } = spawnSync(process.execPath, process.argv.slice(1), { stdio: "inherit",
    env: { ...process.env, NODE_USE_ENV_PROXY: "1" } });
  process.exit(status ?? 1);
}

function fail(message) {
  console.error(`dolly-build: ${message}`);
  process.exit(1);
}
const load = path => import(pathToFileURL(path).href);
const usage = `usage: dolly-build init NAME [PACKAGE...] [--model PROVIDER|ID@ADDRESS]   the folder NAME, a project: Pi with the packages named
       dolly-build init                     lists the packages
       dolly-build add NAME [PACKAGE...] [--model PROVIDER|ID@ADDRESS]    Dollyfile-NAME with these too, every row at its installed pin
       dolly-build Dollyfile-NAME OUT [--browser chrome|chromium|firefox] [--no-browser-sandbox]   the site, built in a browser
       dolly-build start Dollyfile-NAME OUT [PORT]   builds it, serves it on 127.0.0.1, port 8080, and builds it again when a file changes
       dolly-build serve OUT [PORT]         that site on 127.0.0.1, port 8080
       dolly-build check OUT [--ask QUESTION]   opens it in a browser: 0 if the sandbox started (and its agent answered)`;
const { positionals, values: { browser: browserName, "no-browser-sandbox": unsandboxed, help, ask, model: providers = [] } } = (() => {
  try {
    return parseArgs({ allowPositionals: true, options: { browser: { type: "string" }, "no-browser-sandbox": { type: "boolean" }, help: { type: "boolean" }, ask: { type: "string" }, model: { type: "string", multiple: true } } });
  } catch { fail(usage); }
})();
// SOURCE ./FILE /PATH takes a file of the project into the build.
const ownFile = /^SOURCE[ \t]+(\.\S*)[ \t]+(\/\S+)[ \t]*$/;
const ownFiles = text => text.split("\n").map(line => ownFile.exec(line)?.[1]).filter(Boolean);
// A build runs the recipe's programs in the browser: Chrome keeps its OS sandbox
// unless the user turns it off, where the machine has none to give (a container
// without user namespaces). Firefox's system add-on updater resolves its host even behind a proxy.
const sandbox = { chromiumSandbox: !unsandboxed };
const browsers = {
  chrome: options => chromium.launch({ channel: "chrome", headless: true, ...sandbox, ...options }),
  chromium: options => chromium.launch({ headless: true, ...sandbox, ...options }),
  firefox: options => firefox.launch({ headless: true, firefoxUserPrefs: { "extensions.systemAddon.update.enabled": false }, ...options }),
};
// Without --browser: the first of them this machine has.
async function launch(options) {
  for (const name of browserName ? [browserName] : Object.keys(browsers)) {
    try { return await browsers[name](options); } catch (error) {
      // Chrome's own words (measured with user namespaces forbidden), and Chromium's without a setuid helper.
      if (/setuid sandbox is not running|Failed to move to new namespace|No usable sandbox/.test(error.message)) {
        fail("the browser cannot start its OS sandbox on this machine: build with --no-browser-sandbox to run it without one");
      }
      if (!/is not found at|Executable doesn't exist/.test(error.message)) throw error;
    }
  }
  fail(`${browserName ?? "a browser"} is not installed: install Chrome, or Playwright's Chromium with ` +
    "npx playwright-core install chromium-headless-shell");
}
// A browser whose own requests (its vendor's updates, clock, autofill) go to a proxy that refuses
// them: its pages reach this machine and HOSTS. The environment's proxy is the relay's alone: Firefox
// takes HTTP_PROXY from its environment over the proxy it is given and sent its page's own address there.
async function launchQuiet(hosts = []) {
  const refusal = createServer((request, response) => response.writeHead(403).end()).on("connect", (request, socket) => socket.destroy());
  await new Promise(listening => refusal.listen(0, "127.0.0.1", listening));
  const env = Object.fromEntries(Object.entries(process.env).filter(([name]) => !/^(?:https?|all|no)_proxy$/i.test(name)));
  const browser = await launch({ env, proxy: { server: `http://127.0.0.1:${refusal.address().port}`, bypass: ["127.0.0.1", ...hosts].join(",") } });
  return browser.on("disconnected", () => refusal.close());
}
if (help) {
  console.log(usage);
  process.exit();
}
const project = ["init", "add"].includes(positionals[0]);
const listing = positionals[0] === "init" && positionals.length === 1;
const serving = positionals[0] === "serve" && [2, 3].includes(positionals.length);
const starting = positionals[0] === "start" && [3, 4].includes(positionals.length);
const checking = positionals[0] === "check" && positionals.length === 2;
if ((browserName && !browsers[browserName]) || (providers.length && !project) || (project ? positionals.length < 2 && !listing : (positionals.length !== 2 || ["start", "serve"].includes(positionals[0])) && !serving && !starting) || (ask !== undefined && !checking)) fail(usage);
const scope = resolve("node_modules/@daugasauron"), beside = resolve(import.meta.dirname, "../..");
const hostPackage = name => `@daugasauron/${npmPackageName("host", name)}`;
const own = JSON.parse(await readFile(join(import.meta.dirname, "../package.json"), "utf8"));
// packages.json, which scripts/package-npm.mjs writes beside dolly-build: the published
// packages and images with the device host modules each declares, and Pi's packages,
// pi-minimal's, which init's recipe installs, in its order.
const { packages: published, images, pi: piPackages, descriptions } = project
  ? JSON.parse(await readFile(join(import.meta.dirname, "../packages.json"), "utf8")) : {};
// The public model providers whose APIs answer a page, by the name and with the requests Pi has for each.
const providerLines = (await readFile(join(import.meta.dirname, "dolly-build-init/providers.txt"), "utf8")).trim().split("\n");
const providerNames = [...new Set(providerLines.map(line => line.split(" ")[0]))];
const providerRows = name => providerLines.filter(line => line.startsWith(`${name} `)).map(line => line.slice(name.length + 1));
// A model at an address of one's own, ID@ADDRESS, speaks OpenAI's chat completions: its row, and its entry of Pi's models.json.
const ownModels = providers.map(name => /^(.+)@(https?:\/\/[^\s*?#]+?)\/*$/.exec(name)).filter(Boolean).map(([, id, address]) => ({ id, address }));
const chatRow = address => `HTTP POST ${address}/chat/completions authorization`;
const modelRows = [...new Set([...providers.flatMap(providerRows), ...ownModels.map(({ address }) => chatRow(address))])];
const modelsFile = "public/agent/models.json";
const readModels = () => readFile(modelsFile, "utf8").then(JSON.parse, () => ({}));
function withOwnModels(file) {
  file.providers ??= {};
  for (const { id, address } of ownModels) {
    const provider = file.providers[new URL(address).host] ??= { baseUrl: address, api: "openai-completions", apiKey: "the-gateway-holds-it", models: [] };
    provider.models = [...provider.models.filter(model => model.id !== id), { id, name: id, input: ["text"], contextWindow: 128000, maxTokens: 8000 }];
  }
  return `${JSON.stringify(file, null, 2)}\n`;
}
if (listing) {
  for (const [name, description] of Object.entries(descriptions)) console.log(`${name.padEnd(27)} ${description}`);
  process.exit();
}

if (serving) {
  await serve(positionals[1], Number(positionals[2] ?? 8080));
  await new Promise(() => {});
}
if (starting) {
  await start(...positionals.slice(1, 3), Number(positionals[3] ?? 8080));
}
if (checking) {
  await check(positionals[1]);
  process.exit();
}

// The command that installs these packages with the package manager that runs this, each at dolly-build's version.
function install(names, cwd) {
  const manager = /^(pnpm|yarn)\//.exec(process.env.npm_config_user_agent ?? "")?.[1] ?? "npm";
  const command = [manager, manager === "npm" ? "install" : "add", manager === "yarn" ? "--exact" : "--save-exact",
    ...names.map(name => `${name}@${own.version}`)];
  console.log(`dolly-build: ${command.join(" ")}`);
  if (spawnSync(command[0], command.slice(1), { stdio: "inherit", cwd }).status !== 0) fail("that install failed: run it, then this command again");
}

// init and add install what they name and the project lacks, at dolly-build's version, with
// the package manager that runs them: the runtime, each PACKAGE, and the device host modules
// they declare (init: Pi's too, and the keyboard's), which packages.json lists for every
// published package and image (scripts/package-npm.mjs). add also installs at that version
// each Dolly package the project depends on and has at another, as after dolly-build's
// update, the packages its recipe installs and the image it starts FROM, their host modules,
// which a new version may add to, and those the recipe declares itself.
if (project) {
  const named = positionals.slice(2), unknown = named.filter(name => !published[name]);
  if (!validName(positionals[1])) fail(`${positionals[1]}: a name is lowercase letters, digits and dashes, at most 32 bytes`);
  const strange = providers.filter(name => !providerRows(name).length && !ownModels.some(({ id }) => name.startsWith(`${id}@`)));
  if (strange.length) fail(`${strange.join(", ")}: no such model provider. The providers: ${providerNames.join(", ")}; ` +
    "or a model of your own, --model ID@ADDRESS, such as our-model@https://llm.example.com/v1");
  if (unknown.length) fail(`${unknown.join(", ")}: no such package. The packages: ${Object.keys(published).sort().join(", ")}`);
  // A project has a folder of its own: in any other, npm would install into the nearest folder above with a package.json.
  const { dependencies = {}, devDependencies = {} } = JSON.parse(await readFile("package.json", "utf8").catch(() => "{}"));
  if (positionals[0] === "init" && !({ ...dependencies, ...devDependencies })["@daugasauron/dolly-build"]) {
    const [, name] = positionals;
    if (existsSync(name)) fail(`${name}/ is already here: init makes that folder; give another name`);
    await mkdir(name);
    await writeFile(join(name, "package.json"), `${JSON.stringify({ name, version: "0.0.0", private: true, scripts: {
      build: `dolly-build Dollyfile-${name} site`, start: `dolly-build start Dollyfile-${name} site`, check: "dolly-build check site" } }, null, 2)}\n`);
    install(["@daugasauron/dolly-build"], name);
    const { status } = spawnSync(process.execPath, [resolve(name, "node_modules/@daugasauron/dolly-build/scripts/dolly-build.mjs"),
      ...process.argv.slice(2)], { stdio: "inherit", cwd: name });
    if (status === 0) console.log(`\n  cd ${name}\n  npm start     builds the sandbox and serves it at http://127.0.0.1:8080/\n  npm run check     opens it in a browser and says whether it works`);
    process.exit(status ?? 1);
  }
  const recipeLines = positionals[0] === "init" ? [] : (await readFile(`Dollyfile-${positionals[1]}`, "utf8").catch(() => "")).split("\n");
  const recipePackages = recipeLines.map(line => /^(?:FROM|INSTALL)\s+(\S+)/.exec(line)?.[1]).filter(Boolean)
    .map(location => imageFileName(recipeFileName(location)));
  const deviceModules = new Set(Object.values({ ...published, ...images }).flat());
  const declared = recipeLines.map(line => /^REQUIRES HOST ([^@\s]+)@/.exec(line)?.[1]).filter(name => deviceModules.has(name));
  const hosts = [...positionals[0] === "init" ? ["display", "input", ...piPackages.flatMap(name => published[name])] : [], ...declared,
    ...[...named, ...recipePackages].flatMap(name => published[name] ?? images[name] ?? [])];
  // The project's own Dolly packages that are installed at another version.
  const manifest = async directory => JSON.parse(await readFile(join(directory, "package.json"), "utf8").catch(() => "{}"));
  const stale = [];
  for (const name of positionals[0] === "add" ? Object.keys((await manifest(".")).dependencies ?? {}).filter(name => name.startsWith("@daugasauron/dolly")) : []) {
    if ((await manifest(join(scope, basename(name)))).version !== own.version) stale.push(name);
  }
  const missing = [...new Set([...stale,
    ...["@daugasauron/dolly", ...hosts.map(hostPackage)].filter(name => !existsSync(join(scope, basename(name)))),
    // display@0 lays its terminal over a session: the terminal's package holds its packs.
    ...[...named, ...recipePackages.filter(name => published[name] || images[name]), ...hosts.includes("display") ? [terminalPackage] : []]
      .map(name => `@daugasauron/${npmPackageName(published[name] ? "package" : "image", name)}`)
      .filter(name => ![scope, beside].some(parent => existsSync(join(parent, basename(name)))))])];
  if (missing.length) {
    install(missing);
  }
}
if (!existsSync(join(scope, "dolly"))) fail("run it where node_modules/@daugasauron/dolly is installed");

// The installed image and package directories (dolly-image-NAME, dolly-package-NAME):
// each holds its own image's packs, and the catalog and metadata of that image's
// closure. npm installs the packages a package installs beside it, pnpm beside its
// real path, and those dolly-build depends on beside dolly-build's.
const directories = [];
for (const pending = [scope, beside]; pending.length;) {
  const parent = pending.pop();
  for (const name of (await readdir(parent)).filter(name => /^dolly-(image|package)-/.test(name))) {
    const directory = await realpath(join(parent, name));
    if (directories.some(found => found.directory === directory)) continue;
    // Its own image: the one in its catalog whose npm name it has.
    const catalog = JSON.parse(await readFile(join(directory, "dist/dolly-images.json"), "utf8"));
    const kind = /^dolly-(image|package)-/.exec(name)[1];
    const image = catalog.images.find(candidate => npmPackageName(kind, candidate.image) === name)?.image
      ?? fail(`${join(parent, name)} holds no image of its name`);
    directories.push({ directory, package: `@daugasauron/${name}`, image, catalog });
    pending.push(dirname(directory));
  }
}
const definitionOf = ({ catalog, image }) => catalog.images.find(candidate => candidate.image === image);
const installed = (image, kind) => directories.find(candidate => candidate.image === image)
  ?? fail(`${image} is not installed: npm install @daugasauron/${npmPackageName(kind, image)}`);
// The directory whose own image a row names, at the row's pin.
const holder = reference => directories.find(candidate => {
  const definition = definitionOf(candidate);
  return siteReference(definition.dollyfile) === reference.location && definition.sha256 === reference.sha256;
});
// The host module packages: the runtime's own and one package each.
const modules = new Map(), switching = new Set();
for (const name of await readdir(join(scope, "dolly/host"))) {
  if (!existsSync(join(scope, "dolly/host", name, "module.json"))) continue;
  modules.set(name, `dolly/host/${name}/module.json`);
  // A module that switches others (nena) is the page's to give: index.mjs leaves it out.
  if (JSON.parse(await readFile(join(scope, "dolly/host", name, "module.json"), "utf8")).switches) switching.add(name);
}
for (const name of (await readdir(scope)).filter(name => name.startsWith("dolly-host-"))) {
  modules.set(JSON.parse(await readFile(join(scope, name, "module.json"), "utf8")).name, `${name}/module.json`);
}

// A project: the recipe (the template's HTTP rows, INSTALL of Pi's packages and of each
// PACKAGE at the installed pins, then the template's other rows and ENTRY), public/, the
// page's files (the page, its theme, the workspace and a skill), and the workflow that
// builds the site in CI.
const installRow = definition => `INSTALL ${siteReference(definition.dollyfile)} ${definition.sha256}`;
async function scaffold(name, packages) {
  const installs = [...new Set([...piPackages, ...packages])].map(image => definitionOf(installed(image, "package")));
  // display@0 and input@0 are the terminal's screen and keyboard (display@0 lays it over the session).
  // A project that wants the page's Save (snapshot@0) adds its row.
  const hosts = [...new Set(installs.flatMap(definition => definition.hostRequirements).concat("display@0", "input@0"))].sort();
  const template = async file => (await readFile(join(import.meta.dirname, "dolly-build-init", file), "utf8")).replaceAll("__NAME__", name);
  const pages = (await readdir(join(import.meta.dirname, "dolly-build-init/public"), { recursive: true, withFileTypes: true }))
    .filter(entry => entry.isFile()).map(entry => relative(join(import.meta.dirname, "dolly-build-init"), join(entry.parentPath, entry.name)).split(sep).join("/")).sort();
  const files = {
    // The template's HTTP rows follow the REQUIRES HOST rows, before the INSTALL rows (__INSTALL__).
    [`Dollyfile-${name}`]: `DOLLY 8\nAPPLICATION ${name}\n${hosts.map(host => `REQUIRES HOST ${host}\n`).join("")}\n` +
      (await template("Dollyfile")).replace("__MODELS__", modelRows.map(row => `${row}\n`).join("")).replace("__INSTALL__\n", installs.map(definition => `${installRow(definition)}\n`).join("")),
    ...Object.fromEntries(await Promise.all(pages.map(async file => [file, await template(file)]))),
    ...ownModels.length ? { [modelsFile]: withOwnModels({}) } : {},
    [`.github/workflows/${name}.yml`]: await template("workflow.yml"),
  };
  const present = Object.keys(files).filter(file => existsSync(file));
  if (present.length) fail(`${present.join(", ")}: already here, and init replaces no file, so it wrote none. ` +
    "In a folder that has no project yet, it makes the whole of it, in a new folder: run it there, then change the files it wrote");
  for (const [file, text] of Object.entries(files)) {
    await mkdir(dirname(file), { recursive: true });
    await writeFile(file, text);
  }
  // The site and node_modules are built, not kept: a .gitignore, unless the project has one.
  if (!existsSync(".gitignore")) await writeFile(".gitignore", `node_modules/\nsite/\n`);
  console.log(`dolly-build: wrote ${Object.keys(files).join(", ")}` + (providers.length ? "" :
    `\nIt may ask no model yet: npx dolly-build add ${name} --model anthropic (openai, openrouter, ...) adds one, ` +
    "and --model ID@ADDRESS one of your own, such as our-model@https://llm.example.com/v1"));
  // In a folder init made, npm start is said there.
  const { scripts } = JSON.parse(await readFile("package.json", "utf8"));
  if (!scripts?.start) console.log(`  npx dolly-build Dollyfile-${name} site   builds the image and the site, site/ (again after a change)\n` +
    "  npx dolly-build serve site   serves it, as any static host does");
}

// Dollyfile-NAME with every FROM and INSTALL row at the pin of the installed package that
// holds its recipe, as after an update of the packages, and a row for each PACKAGE it
// lacks, with the host modules those, the packages it installs and the image it starts FROM
// declare at their new pins: FROM carries a base's files, not its host modules.
async function add(name, packages) {
  const file = `Dollyfile-${name}`, lines = (await readFile(file, "utf8").catch(() =>
    fail(`${file}: no such recipe here (dolly-build init ${name} writes one)`))).split("\n");
  const held = new Set(), rows = [], repeated = [];
  let repinned = 0;
  for (const [index, line] of lines.entries()) {
    const [, operation, location, pin] = /^(FROM|INSTALL)\s+(\S+)\s+([0-9a-f]{64})\s*$/.exec(line) ?? [];
    if (!operation) continue;
    rows.push(index);
    const directory = directories.find(candidate => candidate.image === imageFileName(recipeFileName(location)));
    if (!directory) fail(`${file}:${index + 1}: no installed package holds ${location}, and none of Dolly's is named so`);
    held.add(directory.image);
    const definition = definitionOf(directory);
    repeated.push(definition);
    if (definition.sha256 !== pin) repinned++;
    lines[index] = `${operation} ${siteReference(definition.dollyfile)} ${definition.sha256}`;
  }
  if (!rows.length) fail(`${file}: not a recipe init wrote: it has no row "INSTALL ADDRESS PIN". Nobody writes those by hand: ` +
    `in a folder that has no project yet, dolly-build init ${name}${packages.map(image => ` ${image}`).join("")} writes the whole recipe, in a new folder`);
  const added = [...new Set(packages)].filter(image => !held.has(image)).map(image => definitionOf(installed(image, "package")));
  lines.splice(rows.at(-1) + 1, 0, ...added.map(installRow));
  const declared = new Set(lines.map(line => /^REQUIRES HOST (\S+)/.exec(line)?.[1]));
  const hosts = [...new Set([...repeated, ...added].flatMap(definition => definition.hostRequirements))].filter(host => !declared.has(host));
  lines.splice(lines.findLastIndex(line => line.startsWith("REQUIRES HOST ")) + 1, 0, ...hosts.map(host => `REQUIRES HOST ${host}`));
  const models = modelRows.filter(row => !lines.includes(row));
  if (models.length) {
    // After the recipe's HTTP rows, or the place init leaves for them, or its host modules.
    const at = ["HTTP ", "# HTTP ", "REQUIRES HOST ", "APPLICATION "].map(start => lines.findLastIndex(line => line.startsWith(start))).find(index => index >= 0);
    lines.splice(at + 1, 0, ...models);
  }
  if (ownModels.length) {
    const text = withOwnModels(await readModels());
    await mkdir(dirname(modelsFile), { recursive: true });
    await writeFile(modelsFile, text);
  }
  await writeFile(file, lines.join("\n"));
  console.log(`dolly-build: ${file}: ${added.length ? `added ${added.map(definition => definition.image).join(", ")}` : "no package added"}` +
    `${hosts.length ? ` (${hosts.join(", ")})` : ""}; rows at a new pin: ${repinned}${models.length ? `; HTTP rows for ${providers.join(", ")}: ${models.length}` : ""}\n` +
    `  npx dolly-build ${file} site   builds it`);
}

// The recipe's own files as the rows the recipe engine knows: each with its address in the image directory and its
// SHA-256. The site holds what the recipe keeps, not the file.
async function withOwnFiles(text, filename) {
  const files = new Map(), lines = text.split("\n");
  for (const [index, line] of lines.entries()) {
    const [, path, destination] = ownFile.exec(line) ?? [];
    if (!path) continue;
    const name = relative(process.cwd(), resolve(path)).split(sep).join("/");
    if (name.startsWith("../")) fail(`${filename}:${index + 1}: ${path} is outside the project: copy it into the folder`);
    const bytes = await readFile(name).catch(() => fail(`${filename}:${index + 1}: ${path}: no such file in the project`));
    const address = `/dist/static/${imageFileName(filename)}/${name}`;
    files.set(address, bytes);
    lines[index] = `SOURCE ${address} ${createHash("sha256").update(bytes).digest("hex")} ${destination}`;
  }
  return { source: lines.join("\n"), files };
}

async function build(recipePath, outArgument) {
  const filename = basename(recipePath), written = await readFile(recipePath, "utf8").catch(() => fail(`${recipePath}: no such recipe here\n${usage}`));
  const { source, files } = await withOwnFiles(written, filename);
  const parsed = inspectDollyfile(source, filename), image = parsed.image;
  if (imageFileName(filename) !== image) fail(`${filename}: name it Dollyfile-${image}`);
  // The build runs the recipe engine of its base, or of the dollyfile package it installs.
  const engine = parsed.artifacts.some(({ operation, location }) => operation === "install" &&
    imageFileName(recipeFileName(location)) === "dollyfile");
  if (!parsed.from && !engine) fail(`${filename}: FROM an installed image, or INSTALL the dollyfile package`);
  if (!existsSync("public/index.html")) fail("public/index.html: the page of the site (dolly-build init writes one)");
  // A rebuild replaces the site it wrote before, and nothing else.
  const earlier = existsSync(outArgument) ? await readdir(outArgument) : [];
  // 0.1.11 and earlier wrote image/ beside the page.
  const previous = ["image", ...earlier.filter(name => versionFolder.test(name)).map(name => `${name}/image`)].map(path => join(outArgument, path))
    .find(path => existsSync(join(path, "dist/dolly-images.json")));
  if (existsSync(outArgument) && !previous) {
    fail(`${relative(process.cwd(), outArgument)}/ exists, and the build did not make it: remove it, or name another. The build makes the whole folder`);
  }
  const { providers: configured = {} } = await readModels().catch(error => fail(`${modelsFile}: ${error.message}`));
  await refuseKeys([recipePath, ...ownFiles(written).map(path => resolve(path)), ...(await readdir("public", { recursive: true, withFileTypes: true })).filter(entry => entry.isFile())
    .map(entry => resolve(entry.parentPath, entry.name))]);
  // Every row that names an image names one of the installed directories at its pin.
  const holders = parsed.artifacts.map(reference => holder(reference) ?? fail(`${filename}:${reference.line}: no installed ` +
    `package holds ${reference.location} at that pin (dolly-build add ${image} writes the installed pins)`));
  // One catalog of their closures: the same image at the same pin in each.
  const records = new Map(), staticSources = new Map(), first = new Map();
  for (const directory of holders) {
    for (const record of directory.catalog.images) {
      if (records.has(record.image) && records.get(record.image).sha256 !== record.sha256) {
        fail(`${directory.package} holds ${record.image} at another pin than ${first.get(record.image)}: install packages of one version`);
      }
      records.set(record.image, record);
      first.set(record.image, first.get(record.image) ?? directory.package);
    }
    for (const entry of directory.catalog.staticSources) staticSources.set(entry.path, entry);
  }
  if (records.has(image)) fail(`${image} is already an image of ${first.get(image)}`);
  const declared = parsed.hostRequirements.map(requirement => requirement.split("@")[0]);
  const missing = declared.filter(name => !modules.has(name));
  if (missing.length) fail(`${image} declares ${missing.join(", ")}: install ${missing.map(hostPackage).join(", ")}`);
  const runtime = join(scope, "dolly/dist");
  const identities = { buildId: (await load(join(runtime, "dolly-build-id.mjs"))).DOLLY_BUILD_ID,
    imageBuildId: (await load(join(runtime, "dolly-image-build-id.mjs"))).DOLLY_IMAGE_BUILD_ID };

  const staging = await mkdtemp(join(dirname(outArgument), ".dolly-build-"));
  try {
    // The page's files and the listing of its workspace, the runtime and the host
    // modules the image declares, as their packages hold them, and the worker
    // that isolates the page where the host sends no headers.
    await cp("public", staging, { recursive: true });
    // A folder the project has not is an empty listing: the page asks for all three.
    for (const tree of ["workspace", "agent", "skills"]) {
      const entries = existsSync(join(staging, tree)) ? await readdir(join(staging, tree), { recursive: true, withFileTypes: true }) : [];
      const files = entries.filter(entry => entry.isFile()).map(entry => relative(join(staging, tree), join(entry.parentPath, entry.name)).split(sep).join("/")).sort();
      await writeFile(join(staging, `${tree}.json`), `${JSON.stringify(files)}\n`);
    }
    const runtimes = [...new Set(["dolly", ...declared.map(module => modules.get(module).split("/")[0])])];
    const giveVersion = await siteVersion(staging, [...runtimes, "image"]);
    for (const name of runtimes) {
      await cp(join(scope, name), join(staging, name), { recursive: true, dereference: true });
    }
    // The image a build of this recipe on this runtime wrote before is kept. The last site stays whole meanwhile: it may be
    // served, and this build may fail.
    if (previous && await built(previous, image, source, identities)) {
      await cp(previous, join(staging, "image"), { recursive: true, preserveTimestamps: true });
      const packs = join(outArgument, packsPath);
      await mkdir(join(staging, packsPath), { recursive: true });
      for (const pack of existsSync(packs) ? await readdir(packs) : []) {
        const [from, to] = [join(packs, pack), join(staging, packsPath, pack)];
        await link(from, to).catch(() => copyFile(from, to));
      }
    } else await buildImage(join(staging, "image"), { filename, source, files, image, parsed, holders, records, staticSources, declared, identities });
    const offered = await offer(join(staging, "image"), image);
    if (offered.length) console.log(`dolly-build: amy installs these packages from the site too: ${offered.join(", ")}`);
    // Its catalog says where the packs are, which every version of the site has at one address.
    const catalog = join(staging, "image/dist/dolly-images.json");
    await writeFile(catalog, `${JSON.stringify({ ...JSON.parse(await readFile(catalog, "utf8")), packs: `../../${packsPath}/` }, null, 2)}\n`);
    await giveVersion();
    await cp(join(scope, "dolly/coi-serviceworker.js"), join(staging, "coi-serviceworker.js"));
    const last = `${staging}-last`;
    if (existsSync(outArgument)) await rename(outArgument, last);
    await rename(staging, outArgument);
    await rm(last, { recursive: true, force: true });
  } catch (error) {
    await rm(staging, { recursive: true, force: true });
    throw error;
  }
  const reaches = siteHttpPolicy(parsed).rules.map(rule => `\n  ${rule.methods.join(" ")} ${rule.origin}${rule.path ?? `${rule.pathPrefix}*`}` +
    (rule.credentialHeaders.length ? ` with ${rule.credentialHeaders.join(" ")}` : ""));
  console.log(`dolly-build: ${relative(process.cwd(), outArgument) || "."} is the site of ${image}: a static host serves it as it lies\n` +
    `dolly-build: its page lets the image make ${reaches.length ? `these requests and no other:${reaches.join("")}` : "no request: the recipe declares no HTTP row"}`);
  // A model of one's own takes a row and an entry of models.json with a key, also where the real one is a gateway's.
  const rows = siteHttpPolicy(parsed).rules.filter(({ methods, path }) => methods.includes("POST") && path?.endsWith("/chat/completions"))
    .map(({ origin, path }) => `${origin}${path}`).filter(address => !providerLines.some(line => line.includes(` ${address} `)));
  const named = new Set(Object.values(configured).map(({ baseUrl }) => `${baseUrl?.replace(/\/+$/, "")}/chat/completions`));
  for (const address of rows.filter(address => !named.has(address))) {
    console.log(`dolly-build: no model is named for ${address}, so Pi will not ask it. This writes ${modelsFile}, with your model's id for ID:\n` +
      `  npx dolly-build add ${image} --model ID@${address.replace(/\/chat\/completions$/, "")}`);
  }
  for (const [provider, { models, apiKey, baseUrl, api }] of Object.entries(configured)) {
    if (models && !apiKey) console.log(`dolly-build: ${modelsFile}: ${provider} has no apiKey, and Pi asks its models only with one. ` +
      `Where a gateway holds the real key, add this beside its baseUrl:\n  "apiKey": "the-gateway-holds-it",`);
    if (models && api === "openai-completions" && !rows.includes(`${baseUrl.replace(/\/+$/, "")}/chat/completions`)) {
      console.log(`dolly-build: the page will refuse ${provider}'s model: Dollyfile-${image} has no row for it. Add this above its first INSTALL:\n  ${chatRow(baseUrl.replace(/\/+$/, ""))}`);
    }
  }
}

// Whoever opens the site reads its files: a key of the shapes providers give out stops the build.
const keyShapes = /\b(?:sk-[\w-]{20,}|AIza[\w-]{30,}|gh[pousr]_\w{30,}|github_pat_\w{30,}|glpat-[\w-]{20,}|xox[abprs]-[\w-]{20,}|A[KS]IA[0-9A-Z]{16})/;
async function refuseKeys(files) {
  for (const file of files) {
    const text = await readFile(file, "latin1"), found = keyShapes.exec(text);
    if (found) fail(`${relative(process.cwd(), file)}:${text.slice(0, found.index).split("\n").length}: ${found[0].slice(0, 7)}... looks like a key, and everyone who opens the page can read ` +
      "this file: give it in the page (/login), or let a gateway of yours hold it");
  }
}

// The policy the site's page applies to the image: its recipe's HTTP rows, which the
// recipe's parser checked as the page does; a recipe without one reaches nothing.
const siteHttpPolicy = parsed => parsed.httpPolicy ?? { rules: [] };

// Whether DIRECTORY holds IMAGE built from SOURCE by the runtime of these IDENTITIES.
async function built(directory, image, source, identities) {
  const read = async file => JSON.parse(await readFile(join(directory, "dist", file), "utf8").catch(() => "null"));
  const [catalog, metadata] = await Promise.all([read("dolly-images.json"), read(`dolly-${image}-system-snapshot.json`)]);
  return catalog?.images.find(record => record.image === image)?.sha256 === createHash("sha256").update(source).digest("hex") &&
    metadata?.buildId === identities.imageBuildId && metadata?.runtimeBuildId === identities.buildId;
}

// A request of the build's, which the page's broker admitted, fetched by Node: a host
// without CORS headers, a redirect between hosts and the environment's proxy (above)
// work as on any machine. /relay/SCHEME/HOST/PATH?QUERY names it; a build's steps reach
// any host, as a session's programs do on Dolly's site, and each host is named once.
const reached = new Set();
const unsent = new Set(["host", "connection", "origin", "referer", "cookie", "accept-encoding", "content-length"]);
const unreturned = new Set(["connection", "content-encoding", "content-length", "transfer-encoding", "set-cookie"]);
async function relay(request, response, url) {
  const [scheme, ...rest] = url.pathname.slice("/relay/".length).split("/");
  if (!["http", "https"].includes(scheme) || !rest.length) return response.writeHead(400).end();
  const target = new URL(`${scheme}://${rest.join("/")}${url.search}`);
  if (!reached.has(target.origin)) {
    reached.add(target.origin);
    process.stderr.write(`dolly-build: the build reaches ${target.origin}\n`);
  }
  const headers = Object.entries(request.headers).filter(([name]) => !unsent.has(name) && !name.startsWith("sec-"));
  const chunks = [];
  for await (const chunk of request) chunks.push(chunk);
  try {
    const answer = await fetch(target, { method: request.method, headers, redirect: "follow",
      body: ["GET", "HEAD"].includes(request.method) ? undefined : Buffer.concat(chunks) });
    // x-dolly-relay-url: where the redirects followed ended, for the page (page-image-build.mjs).
    response.writeHead(answer.status, { ...Object.fromEntries([...answer.headers].filter(([name]) => !unreturned.has(name))),
      ...isolationHeaders, "x-dolly-relay-url": answer.url });
    if (answer.body) Readable.fromWeb(answer.body).pipe(response); else response.end();
  } catch (error) {
    response.writeHead(502, { "content-type": "text/plain" }).end(`${target.origin}: ${error.cause?.message ?? error.message}\n`);
  }
}

// The image directory, laid out as an image package: the closures' metadata and
// recipes, this recipe beside them, the image's metadata and packs, its package
// index and its index.mjs. Every installed directory's packs are served for the
// build alone: a package's directory holds its own, and npm installs the packages
// it installs beside it.
async function buildImage(directory, { filename, source, files, image, parsed, holders, records, staticSources, declared, identities }) {
  await mkdir(directory);
  for (const holding of new Set(holders)) {
    await cp(holding.directory, directory, { recursive: true, filter: path => ![
      join(holding.directory, "dist/packs"), join(holding.directory, "dist/dolly-images.json"), join(holding.directory, "index.mjs"),
      join(holding.directory, "amy-index.txt"), join(holding.directory, "package.json"), join(holding.directory, "README.md")].includes(path) });
  }
  await writeFile(join(directory, filename), source);
  const ownSources = [];
  for (const [path, bytes] of files) {
    await mkdir(dirname(join(directory, path)), { recursive: true });
    await writeFile(join(directory, path), bytes);
    ownSources.push({ path, sha256: createHash("sha256").update(bytes).digest("hex"), byteLength: bytes.length });
  }
  // An image a person opens gets the terminal display@0 lays over it (host/display/terminal.mjs):
  // its record and metadata here, its packs once the image's are written, from the installed
  // directory that holds them (an image package's).
  // Every package lists the terminal and keeps its metadata; an image package holds its packs too.
  const terminalMetadata = `dist/dolly-${terminalPackage}-system-snapshot.json`;
  const holdsTerminal = ({ directory }) => existsSync(join(directory, terminalMetadata)) &&
    JSON.parse(readFileSync(join(directory, terminalMetadata), "utf8")).packs
      .every(({ sha256 }) => existsSync(join(directory, `dist/packs/${sha256}.snapshot.gz`)));
  const terminal = declared.includes("display") && (directories.find(holdsTerminal) ??
    fail(`${image} declares display@0: install an image package, which holds the terminal`));
  if (terminal) {
    records.set(terminalPackage, terminal.catalog.images.find(record => record.image === terminalPackage));
    await copyFile(join(terminal.directory, terminalMetadata), join(directory, terminalMetadata));
  }
  const graph = await loadRecipeGraph(reference => readFile(join(directory, sitePath(reference).slice(1))), siteReference(filename));
  // The site's page admits the requests the recipe declares, and none without a declaration.
  const catalog = [...records.values(), { ...catalogRecord({ image, filename, source, parsed }, graph), httpPolicy: siteHttpPolicy(parsed) }];
  const writeCatalog = sources => writeFile(join(directory, "dist/dolly-images.json"), catalogJson(catalog, sources));
  await writeCatalog([...staticSources.values(), ...ownSources]);

  const page = "<!doctype html><title>dolly-build</title>";
  // The packages at their names (the runtime at /dolly/, the host modules beside it).
  const roots = [["/", scope], ["/image/", directory],
    ...directories.map(installed => ["/image/dist/packs/", join(installed.directory, "dist/packs")])];
  const server = createServer(async (request, response) => {
    const url = new URL(request.url, "http://127.0.0.1");
    if (url.pathname.startsWith("/relay/")) return relay(request, response, url);
    const path = decodeURIComponent(url.pathname);
    if (path === "/") return response.writeHead(200, { ...isolationHeaders, "content-type": "text/html" }).end(page);
    for (const [prefix, root] of roots.toReversed().filter(([prefix]) => path.startsWith(prefix))) {
      const file = resolve(root, path.slice(prefix.length));
      if (!file.startsWith(root + sep)) break;
      const found = await stat(file).catch(() => null);
      if (found?.isFile()) {
        response.writeHead(200, { ...isolationHeaders, "content-length": found.size,
          "content-type": mimeTypes.get(extname(file)) ?? "application/octet-stream" });
        return void createReadStream(file).on("error", () => response.destroy()).pipe(response);
      }
    }
    response.writeHead(404).end();
  });
  await new Promise(listening => server.listen(0, "127.0.0.1", listening));
  const origin = `http://127.0.0.1:${server.address().port}`;
  // What the build asks of this server through the relay is not a host it reaches.
  reached.add(origin);
  // The page reaches this server alone, the build's network through relay().
  const browser = await launchQuiet();
  let inputs;
  try {
    const tab = await browser.newPage();
    tab.setDefaultTimeout(0);
    await tab.exposeFunction("dollyBuildLog", text => void process.stderr.write(text));
    await tab.goto(`${origin}/`);
    ({ inputs } = await tab.evaluate(`(${buildImageInPage})(${JSON.stringify(`${origin}/dolly/`)}, ` +
      `${JSON.stringify(`${origin}/image/`)}, ${JSON.stringify(image)}, undefined, ` +
      `${JSON.stringify([...modules.values()].map(path => `${origin}/${path}`))}, ${JSON.stringify(`${origin}/relay/`)})`));
    await savePageSnapshot(tab, join(directory, `dist/dolly-${image}-system.snapshot`));
  } finally {
    await browser.close();
    server.close();
  }

  await writeCatalog([...staticSources.values()]);
  for (const path of files.keys()) await rm(join(directory, path));

  // Checked and described as the catalog's images are, by the runtime it runs on.
  const runtime = join(scope, "dolly/dist");
  const snapshotPath = join(directory, `dist/dolly-${image}-system.snapshot`), snapshot = await readLargeFile(snapshotPath);
  const decoded = decodeSystemSnapshot(snapshot);
  const entry = verifySnapshotIdentity({ image, source, parsed }, graph, decoded,
    await readWasmInterface(join(runtime, "dolly-process-0.wasm")),
    (await load(join(runtime, "dolly-process-abi.mjs"))).DOLLY_PROCESS_ABI_DIGEST);
  const packed = await ensureSnapshotPacks(join(directory, "dist"),
    snapshotMetadata(image, graph, imageInputs(inputs), snapshot, decoded, entry, identities));
  await writeFile(join(directory, `dist/dolly-${image}-system-snapshot.json`), metadataJson(packed));
  await rm(snapshotPath);
  for (const { sha256 } of terminal ? JSON.parse(await readFile(join(directory, terminalMetadata), "utf8")).packs : []) {
    const pack = `dist/packs/${sha256}.snapshot.gz`;
    await copyFile(join(terminal.directory, pack), join(directory, pack));
  }

  await writeFile(join(directory, "index.mjs"), indexSource(image, declared.filter(name => !switching.has(name)).map(name => `../${modules.get(name)}`)));
}

// The site's package index, which amy reads: the packages the image holds, and those it does not
// that the project's package.json depends on, their packs with them, so that a session installs
// them from the site alone. Resolves to the names of the latter.
async function offer(directory, image) {
  const catalogPath = join(directory, "dist/dolly-images.json");
  const { images: records, staticSources } = JSON.parse(await readFile(catalogPath, "utf8"));
  const held = heldPackages(records, image);
  const { dependencies = {} } = JSON.parse(await readFile("package.json", "utf8").catch(() => "{}"));
  const offered = directories.filter(installed => dependencies[installed.package] &&
    installed.package.startsWith("@daugasauron/dolly-package-") && !held.includes(installed.image) && installed.image !== terminalPackage);
  for (const installed of offered) {
    for (const record of installed.catalog.images) {
      const present = records.find(({ image }) => image === record.image);
      if (!present) records.push(record);
      else if (present.sha256 !== record.sha256) throw new Error(`${installed.package} holds ${record.image} at another pin than the image: install packages of one version`);
    }
    for (const entry of installed.catalog.staticSources) if (!staticSources.some(({ path }) => path === entry.path)) staticSources.push(entry);
    // Its closure's recipes and metadata, as the image's own are beside it.
    await cp(installed.directory, directory, { recursive: true, force: false, filter: path => ![
      join(installed.directory, "dist/packs"), join(installed.directory, "dist/dolly-images.json"), join(installed.directory, "index.mjs"),
      join(installed.directory, "amy-index.txt"), join(installed.directory, "package.json"), join(installed.directory, "README.md")].includes(path) });
  }
  // The packages they install, which npm installed as their dependencies.
  const wanted = new Set(offered);
  for (const { directory: at } of wanted) {
    for (const name of Object.keys(JSON.parse(await readFile(join(at, "package.json"), "utf8")).dependencies ?? {})) {
      const needed = directories.find(installed => installed.package === name);
      if (needed) wanted.add(needed);
    }
  }
  const closure = [...wanted].map(({ image }) => image).filter(name => !held.includes(name));
  for (const name of closure) {
    for (const { sha256 } of JSON.parse(await readFile(join(directory, `dist/dolly-${name}-system-snapshot.json`), "utf8")).packs) {
      const pack = `dist/packs/${sha256}.snapshot.gz`;
      if (existsSync(join(directory, pack))) continue;
      const holding = directories.find(installed => existsSync(join(installed.directory, pack)));
      if (!holding) throw new Error(`no installed package holds a pack of ${name}`);
      await copyFile(join(holding.directory, pack), join(directory, pack));
    }
  }
  if (offered.length) await writeFile(catalogPath, catalogJson(records, staticSources));
  // Described as the installed directories' indexes describe them.
  const descriptions = new Map();
  for (const installed of directories) {
    const text = await readFile(join(installed.directory, "amy-index.txt"), "utf8").catch(() => "");
    for (const [name, description] of indexDescriptions(text)) descriptions.set(name, description);
  }
  await writeFile(join(directory, "amy-index.txt"), amyIndex(records.filter(({ image }) => [...held, ...closure].includes(image)), descriptions));
  return offered.map(({ image }) => image);
}

// The site, on this machine alone; any static host serves the same files. Port 0 is a free one. Resolves to its address.
async function serve(out, port) {
  const directory = resolve(out);
  if (!existsSync(join(directory, "index.html"))) fail(`${out}/ is not built yet: run npm run build first, then this again. The build makes ${out}/, nothing in it is written by hand`);
  const server = createServer((request, response) => {
    let path;
    try { path = decodeURIComponent(new URL(request.url, "http://127.0.0.1").pathname); } catch { return response.writeHead(400).end(); }
    sendFile(response, resolve(directory, `.${path.endsWith("/") ? `${path}index.html` : path}`), directory);
  }).on("error", error => fail(error.code === "EADDRINUSE" ? `port ${port} is taken: ${starting ? "npm start --" : `npx dolly-build serve ${out}`} ${port + 1}` : error.message));
  await new Promise(listening => server.listen(port, "127.0.0.1", listening));
  const address = `http://127.0.0.1:${server.address().port}/`;
  if (!checking) console.log(`dolly-build: ${address}   (Ctrl+C ends it)`);
  return address;
}

// Builds in a process of its own, so that a build that fails leaves the last site served.
async function start(recipe, out, port) {
  const options = [...browserName ? ["--browser", browserName] : [], ...unsandboxed ? ["--no-browser-sandbox"] : []];
  const build = () => new Promise(done => spawn(process.execPath, [process.argv[1], recipe, out, ...options], { stdio: "inherit" }).once("exit", done));
  // The files are looked at, not watched: Node's recursive watch loses a file that an editor saves by replacing it.
  const written = async () => (await Promise.all([recipe, ...ownFiles(await readFile(recipe, "utf8").catch(() => "")), ...(await readdir("public", { recursive: true })).map(file => join("public", file))]
    .map(file => stat(file).then(({ mtimeMs, size }) => `${file} ${mtimeMs} ${size}`, () => "")))).join("\n");
  const pause = () => new Promise(over => setTimeout(over, 400));
  let last = await written();
  if (await build() !== 0) process.exit(1);
  await serve(out, port);
  for (;; await pause()) {
    let now = await written();
    if (now === last) continue;
    // An editor writes in several steps: a build waits until they are over.
    while (last !== now) [last, now] = [now, await pause().then(written)];
    console.log(await build() === 0 ? "dolly-build: built again: reload the page" : "dolly-build: the page is still the last one that was built");
  }
}

// Opens the site as its user does. With --ask, leaves Pi for the shell, as Ctrl+D does in the start
// init writes, and asks Pi there, whose exit says whether the model answered.
async function check(out) {
  const address = await serve(out, 0), errors = [];
  // The hosts of the recipe's HTTP rows, which the site's catalog has.
  const version = (await readdir(out)).find(name => versionFolder.test(name));
  const { images } = JSON.parse(await readFile(join(out, version, "image/dist/dolly-images.json"), "utf8"));
  const browser = await launchQuiet(images.flatMap(({ httpPolicy }) => httpPolicy?.rules ?? []).map(({ origin }) => new URL(origin).hostname));
  const refuse = async message => {
    await browser.close();
    fail([message, ...errors].join("\n  "));
  };
  const page = await browser.newPage();
  const failure = new Promise(failed => page.on("pageerror", error => { errors.push(error.message); failed("failed"); }));
  page.on("console", message => { if (message.type() === "error") errors.push(message.text()); });
  await page.goto(address);
  // Until boot() resolves, window.dolly is the page's element of that id.
  const started = page.waitForFunction(() => document.documentElement.dataset.dollyStatus === "failed" ? "failed" : window.dolly?.submit && "ready", null, { timeout: 180_000 })
    .then(handle => handle.jsonValue(), () => "late");
  const state = await Promise.race([started, failure]);
  if (state !== "ready") await refuse(state === "failed" ? `the sandbox did not start. ${await page.locator("#bootstrap-log").textContent({ timeout: 1000 }).catch(() => "")}`
    : "the sandbox did not start in three minutes (public/main.mjs must set window.dolly to what boot() resolves to)");
  const shows = (pattern, seconds) => page.evaluate(([source, seconds]) => Promise.race([
    window.dolly.waitForInteractiveTerminal(new RegExp(source), "the check", 0).then(() => true, () => false),
    new Promise(late => setTimeout(late, seconds * 1000, false))]), [pattern.source, seconds]);
  const screen = async () => (await page.evaluate(() => window.dolly.visibleTerminalText())).split("\n").map(line => line.trimEnd()).filter(Boolean).join("\n");
  // What starts draws its first screen in steps: it is done when three seconds change nothing.
  let before, now = "";
  for (let waited = 0; (!now || now !== before) && waited < 60; waited += 3) {
    await page.waitForTimeout(3000);
    [before, now] = [now, await screen()];
  }
  if (!now) await refuse("the sandbox started and its screen stayed empty for a minute");
  if (ask === undefined) {
    console.log(`${now}\ndolly-build: the sandbox started; its first screen is above`);
  } else {
    await page.keyboard.press("Control+d");
    if (!await shows(/Pi exited; this is a Slop shell\.[\s\S]*\$\s*$/, 30)) await refuse(`--ask needs the start init writes, Pi and then a shell, and Ctrl+D did not end Pi. The screen:\n${await screen()}`);
    const command = `clear; pi --offline -p '${ask.replaceAll("'", "'\\''").replaceAll("\n", " ")}'`;
    const status = await page.evaluate(command => Promise.race([window.dolly.submit(command), new Promise(late => setTimeout(late, 300_000, "late"))]), command);
    console.log(await screen());
    if (status !== 0) await refuse(status === "late" ? "no answer in five minutes" : `the agent did not answer (Pi ended with ${status})`);
    console.log("dolly-build: the agent answered; its words are above");
  }
  await browser.close();
}

// FILE under ROOT, with the headers an isolated page needs, or 404.
async function sendFile(response, file, root) {
  const found = file.startsWith(root + sep) && await stat(file).catch(() => null);
  if (!found?.isFile()) return response.writeHead(404).end();
  response.writeHead(200, { ...isolationHeaders, "content-length": found.size, "content-type": mimeTypes.get(extname(file)) ?? "application/octet-stream" });
  // A build may take the file away meanwhile: the page is then loaded again.
  createReadStream(file).on("error", () => response.destroy()).pipe(response);
}

// Last, once every constant above is initialized: the relay reads them during a build.
try {
  if (project) await (positionals[0] === "init" ? scaffold : add)(positionals[1], positionals.slice(2));
  else await build(...positionals.map(path => resolve(path)));
} catch (error) {
  // Words of a Dockerfile, and a step that failed, whose own output stands above.
  if (/: (?:invalid (?:COPY|RUN|SOURCE)|unknown directive \S+)$/.test(error.message)) {
    fail(`${error.message}. A recipe is not a Dockerfile: a file of yours comes in with SOURCE ./FILE /PATH; ` +
      "a command is SLOP and the command, as in the example of a tool in the recipe");
  }
  fail(/Dolly bootstrap failed/.test(error.message) ? "a step of the recipe failed; the lines above say which, and why" : error.message);
}
