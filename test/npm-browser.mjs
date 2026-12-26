// The npm packages as a stranger uses them: packed from this checkout, served by
// a registry of their own, installed into an empty app with the command and the
// page of docs/embedding.md, and served as they lie with cross-origin isolation.
// Everything after the packing runs offline: in a network namespace of its own,
// whose only network is loopback. Every other address is this process's recorder,
// which notes each name asked of DNS and each connection, and the test ends
// asserting that it noted nothing: no request of npm install from the test's
// registry, dolly-build, its browser, the static server, the pages or the images
// left the machine.
// - Every image and host module depends on the runtime alone, a package also on the
//   packages it installs.
// - The guide's page boots default, which enables exactly its host modules but
//   nena@0: an embedding gives the module that switches others only by naming it,
//   and without it the session enables nothing.
// - A page that adds nena@0 and every other device module loads them all, enables
//   gpu@0; amy reads another directory only once it enables http@0, under the
//   policy the page gives boot().
// - A page that lacks a module the image requires, or isolation, says so.
// - docs/npm.md's Pi agent, as written: dolly-build alone is installed, and its init
//   installs what the project it writes needs (Git, Python, Neovim); add puts jq,
//   SQLite, NumPy and Matplotlib into the recipe. dolly-build builds the image in the
//   browser under test (the first time in the one it finds itself) into a site that a
//   plain static server without isolation headers serves: every file the page asks for
//   is there, and the page isolates itself. Pi starts with the extension, the skills
//   (the template's and one of the project's own with a script), the instructions, the
//   tools (the template's, the packages' and a C program the recipe compiles), the
//   workspace and the user's theme; the page admits the requests the recipe's HTTP rows
//   declare, the model provider's init was given and one of the test's, and refuses another path,
//   method, host and provider; a project whose init names none may ask none; Neovim
//   edits a file; Python draws a figure with NumPy and Matplotlib; Save, whose row init's
//   recipe leaves out and the project adds, keeps a session the page opens again from its
//   address. A change to the page alone is built again
//   without building the image.
// - The README alone: its first command, in a folder of another project, makes a folder of its own and leaves
//   that project as it was; its example, every file as the README has it but for the two addresses, writes with
//   the company's model and reads the API; other instructions take effect with the image kept; a key in a file
//   stops the build.
// - The project as CI builds it: committed, cloned, and the workflow's own npm ci and
//   build lines run in the clone write the same site.
// - The second browser shows what is the browser's: the pages, dolly-build's build in it and Pi's
//   site; the rest is npm's, dolly-build's and the image's, and the first browser's.
// - A project of an older version: after dolly-build is installed at the new one, add
//   installs the project's packages at it and writes the recipe's pins again, with the
//   host modules its packages declare since, declared and installed.
// - dolly-build says its usage, and lists the packages there are with what each is; a wrong name
//   gets the names alone. The documents its README links are in node_modules.
// - Every example of the packages' READMEs (config/npm-examples.md), run in one sandbox that has them.
// - python-data as its package's README has it: installed as the README says, its
//   page runs NumPy, pandas and Matplotlib, and a recipe of the project's own on the
//   README's FROM row, whose build runs Python with them and pip installs a wheel
//   from an index that sends no CORS headers and redirects once, boots with its
//   result and the package; built again with HTTP_PROXY set, the build reaches the
//   index through that proxy.
// Usage: node test/npm-browser.mjs [chromium|firefox ...]
// With DOLLY_NPM_PACKS naming a directory of this version's tarballs (the release checklist's,
// which it publishes), it tests those in place of packing the checkout's.
import assert from "node:assert/strict";
import { execFile, execFileSync, spawn, spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import { createSocket } from "node:dgram";
import { createServer } from "node:http";
import { connect, createServer as createTcpServer } from "node:net";
import { existsSync } from "node:fs";
import { copyFile, mkdir, mkdtemp, readFile, readdir, rm, stat, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { extname, join, resolve } from "node:path";
import { promisify } from "node:util";
import { chromium, firefox } from "playwright-core";
import { registryHandler, registryPackages } from "../scripts/npm-registry.mjs";
import { createGitTransportFixture } from "./fixtures/git-transport.mjs";
import { versionFolder } from "../scripts/site-version.mjs";
import { inspectDollyfile } from "../site/dollyfile-view.mjs";
import { isolationHeaders, mimeTypes } from "../scripts/serve.mjs";
import { DOLLY_VERSION as checkoutVersion } from "../page/version.mjs";

const projectDir = resolve(import.meta.dirname, "..");
const names = process.argv.length > 2 ? process.argv.slice(2) : ["chromium", "firefox"];
const work = await mkdtemp(join(tmpdir(), "dolly-npm-"));
const packs = join(work, "packs");
const scope = "@daugasauron/dolly";
// The packages a project of dolly-build's needs, and those they depend on, again at an older
// VERSION, as scripts/package-npm.mjs OUT VERSION writes them: only package.json names a version.
async function packOlder(version) {
  const tarballs = new Map((await readdir(packs)).filter(file => file.endsWith(".tgz")).map(file =>
    [JSON.parse(execFileSync("tar", ["-xzOf", join(packs, file), "package/package.json"], { encoding: "utf8" })), file])
    .map(([manifest, file]) => [manifest.name, { manifest, file }]));
  const needed = new Set([`${scope}-build`, `${scope}-package-git`, `${scope}-package-display`,
    ...[...tarballs.keys()].filter(name => name.startsWith(`${scope}-host-`))]);
  for (const name of needed) {
    for (const dependency of Object.keys(tarballs.get(name).manifest.dependencies ?? {})) if (tarballs.has(dependency)) needed.add(dependency);
  }
  for (const name of needed) {
    const { manifest, file } = tarballs.get(name), directory = join(work, "older", file);
    await mkdir(directory, { recursive: true });
    execFileSync("tar", ["-xzf", join(packs, file), "-C", directory]);
    for (const dependency of Object.keys(manifest.dependencies ?? {})) if (tarballs.has(dependency)) manifest.dependencies[dependency] = version;
    await writeFile(join(directory, "package/package.json"), JSON.stringify({ ...manifest, version }));
    // Fast: a package's packs are compressed already.
    execFileSync("tar", ["-I", "gzip -1", "-cf", join(packs, `older-${file}`), "-C", directory, "package"]);
    await rm(directory, { recursive: true });
  }
}
if (!process.env.DOLLY_NPM_OFFLINE) {
  try {
    const tested = process.env.DOLLY_NPM_PACKS;
    if (tested) {
      await mkdir(packs);
      for (const name of (await readdir(tested)).filter(name => name.endsWith(".tgz"))) await copyFile(resolve(tested, name), join(packs, name));
    } else execFileSync("node", [resolve(projectDir, "scripts/package-npm.mjs"), packs], { stdio: "ignore" });
    // For the update.
    await packOlder(`${checkoutVersion}-rc.0`);
    // dolly-build starts its browser with playwright-core, which the registry holds too.
    execFileSync("npm", ["pack", "--silent", "--pack-destination", packs], { cwd: resolve(projectDir, "node_modules/playwright-core") });
    // The namespace: loopback up, every other address local, and each TCP and UDP
    // packet to one routed to port 9; then this file again as the user who ran it.
    const route = ["ip link set lo up", "ip route add local 0.0.0.0/0 dev lo", "ip -6 route add local ::/0 dev lo",
      "sysctl -qw net.ipv4.ip_unprivileged_port_start=0",
      ...[["iptables", "127.0.0.0/8"], ["ip6tables", "::1"]].flatMap(([table, loopback]) => ["tcp", "udp"]
        .map(protocol => `${table} -t nat -A OUTPUT -p ${protocol} ! -d ${loopback} -j REDIRECT --to-ports 9`))].join(" && ");
    const { status } = spawnSync("unshare", ["-rn", "sh", "-c", `${route} && uid=$0 gid=$1 && shift && ` +
      'exec unshare --user --map-user="$uid" --map-group="$gid" -- "$@"', String(process.getuid()), String(process.getgid()),
      process.execPath, import.meta.filename, ...names], { stdio: "inherit", env: { ...process.env, DOLLY_NPM_OFFLINE: packs } });
    process.exitCode = status ?? 1;
  } finally {
    await rm(work, { recursive: true, force: true });
  }
  process.exit();
}

// The recorder: DNS at the resolver's address answers every name NXDOMAIN, and port 9
// takes every other connection and datagram, each noted with what names its host.
const attempts = [];
function serverName(bytes) {
  const host = /^[A-Z]+ \S+ HTTP\/1\.[01]\r\n(?:[^\r\n]*\r\n)*?host: *([^\r\n]+)/i.exec(bytes.toString("latin1"));
  if (host) return `http ${host[1]}`;
  // A TLS ClientHello's server_name extension.
  if (bytes[0] === 0x16 && bytes[5] === 1) {
    let at = 43;
    at += 1 + bytes[at];
    at += 2 + bytes.readUInt16BE(at);
    at += 1 + bytes[at];
    for (const end = at + 2 + bytes.readUInt16BE(at), start = at += 2; at + 4 <= end && start;) {
      const [type, length] = [bytes.readUInt16BE(at), bytes.readUInt16BE(at + 2)];
      if (type === 0) return `tls ${bytes.subarray(at + 9, at + 4 + length).toString("latin1")}`;
      at += 4 + length;
    }
  }
  return `${bytes.length} bytes`;
}
const dns = createSocket("udp4").on("message", (query, peer) => {
  const labels = [];
  let at = 12;
  for (; query[at]; at += query[at] + 1) labels.push(query.subarray(at + 1, at + 1 + query[at]).toString("latin1"));
  attempts.push(`dns ${labels.join(".")}`);
  const answer = Buffer.from(query.subarray(0, at + 5));
  answer.writeUInt16BE(0x8183, 2);
  answer.fill(0, 6, 12);
  dns.send(answer, peer.port, peer.address);
});
await new Promise(bound => dns.bind(53, "127.0.0.53", bound));
const sink = createTcpServer(socket => {
  const attempt = attempts.push(`tcp ${socket.localAddress}`) - 1;
  socket.on("error", () => {}).once("data", bytes => {
    attempts[attempt] = `tcp ${serverName(bytes)}`;
    socket.destroy();
  });
});
await new Promise(listening => sink.listen(9, listening));
const datagrams = createSocket("udp6").on("message", bytes => attempts.push(`udp ${bytes.length} bytes`));
await new Promise(bound => datagrams.bind(9, bound));
// The recorder notes what leaves, by name and by address.
await fetch("https://example.com/").catch(() => {});
await fetch("https://192.0.2.1/", { signal: AbortSignal.timeout(5000) }).catch(() => {});
assert.ok(attempts.includes("dns example.com") && attempts.some(attempt => attempt.startsWith("tcp ")), attempts.join(", "));
attempts.length = 0;

// What an image's recipe declares, which its page enables and nothing more.
const { default: catalog } = await import("../dist/dolly-images.json", { with: { type: "json" } });
const declared = image => catalog.images.find(definition => definition.image === image).hostRequirements.toSorted();
// page.evaluate has no deadline of its own.
const within = (promise, seconds, what) => Promise.race([promise, new Promise((_, reject) =>
  setTimeout(() => reject(new Error(`${what} took over ${seconds} s`)), seconds * 1000))]);
const listen = server => new Promise(resolveServer => server.listen(0, "127.0.0.1", () => resolveServer(server)));
const origin = server => `http://127.0.0.1:${server.address().port}`;
const servers = [];
// The proxy the browsers' own requests go to: it refuses each and notes its host.
const vendors = new Set();
const refusal = await listen(createServer((request, response) => {
  vendors.add(new URL(request.url).host);
  response.writeHead(403).end();
}).on("connect", (request, socket) => {
  vendors.add(request.url);
  socket.destroy();
}));
servers.push(refusal);
try {
  // A registry that holds these packages alone, as npmjs would serve them: each at this
  // checkout's version, the latest, and at a prerelease of it.
  const packages = await registryPackages(process.env.DOLLY_NPM_OFFLINE), published = packages.latest;
  // The packages' own rule: the runtime depends on nothing, every other package on the runtime,
  // at its version; a Dolly package also on the packages it installs, and dolly-build on the
  // playwright-core it starts browsers with and the packages its init's recipe installs.
  for (const { manifest } of published.values()) {
    if (manifest.name === "playwright-core") continue;
    assert.equal(manifest.peerDependencies, undefined, manifest.name);
    if (manifest.name === "@daugasauron/dolly") { assert.equal(manifest.dependencies, undefined); continue; }
    const { "@daugasauron/dolly": runtime, ...others } = manifest.dependencies;
    assert.equal(runtime, manifest.version, manifest.name);
    for (const [name, version] of Object.entries(others)) {
      if (manifest.name === "@daugasauron/dolly-build" && name === "playwright-core") continue;
      assert.ok((manifest.name.startsWith("@daugasauron/dolly-package-") || manifest.name === "@daugasauron/dolly-build") &&
        name.startsWith("@daugasauron/dolly-package-") &&
        published.has(name) && version === manifest.version, `${manifest.name} depends on ${name}@${version}`);
    }
  }
  const registry = await listen(createServer(registryHandler(packages, () => origin(registry))));
  servers.push(registry);
  const guide = await readFile(resolve(projectDir, "docs/embedding.md"), "utf8");
  const blocks = language => [...guide.matchAll(new RegExp("```" + language + "\\n([\\s\\S]*?)```", "g"))].map(([, text]) => text);
  // npm as a stranger has it: an empty cache, and only this registry, which
  // answers from this process (so npm runs beside it, not blocking it).
  const environment = { ...process.env, npm_config_registry: `${origin(registry)}/`, npm_config_cache: join(work, "npm-cache"),
    npm_config_audit: "false", npm_config_fund: "false", npm_config_update_notifier: "false" };
  const npm = (app, command) => promisify(execFile)("sh", ["-c", command.replace(/\\\n/g, " ")], { cwd: app, env: environment });
  const app = join(work, "app");
  await mkdir(app);
  await npm(app, "npm init --yes");
  const [install, more] = blocks("sh");
  await npm(app, install);
  await npm(app, more);

  // docs/npm.md's Pi agent: its first block of commands, the last of which serves the
  // site, and its Tools block, which adds packages; the test adds two more for a figure.
  const npmGuide = await readFile(resolve(projectDir, "docs/npm.md"), "utf8");
  const guideBlocks = [...npmGuide.matchAll(/```sh\n([\s\S]*?)```/g)].map(([, text]) => text.replace(/\\\n/g, " ").trim().split("\n"));
  const [[piInit, piInstall, scaffold, buildCommand, serveCommand], [addCommand]] = guideBlocks;
  const piApp = join(work, "pi-app");
  await mkdir(piApp);
  await npm(piApp, piInit);
  await npm(piApp, piInstall);
  // The command says how it is used and what packages there are, each in a message of its own.
  const refused = command => npm(piApp, command).then(() => assert.fail(`${command} succeeded`), error => error.stderr);
  assert.match((await npm(piApp, "npx dolly-build --help")).stdout, /^usage: (?:[^\n]+\n){7}$/);
  assert.match(await refused("npx dolly-build"), /^dolly-build: usage: /);
  assert.match((await npm(piApp, "npx dolly-build init")).stdout, /^nvim +\S.*$/m);
  for (const name of ["dolly", "dolly-build"]) {
    const directory = join(piApp, "node_modules/@daugasauron", name);
    for (const [, link] of (await readFile(join(directory, "README.md"), "utf8")).matchAll(/\]\(([^)#:]+\.md)/g)) {
      assert(existsSync(join(directory, link)), `${name}'s README links ${link}`);
    }
  }
  assert.match(await refused("npx dolly-build init my-pi git no-such-package"), /^dolly-build: no-such-package: no such package\. The packages: .*\bnvim\b.*\n$/);
  assert.match(await refused("npx dolly-build init my-pi git --model no-such-model"), /^dolly-build: no-such-model: no such model provider\. The providers: .*\banthropic\b.*\n$/);
  // init installs what it names and lacks: nothing but dolly-build was installed.
  await npm(piApp, scaffold);
  await npm(piApp, addCommand);
  await npm(piApp, "npx dolly-build add my-pi numpy matplotlib git-http");
  const dependencies = JSON.parse(await readFile(join(piApp, "package.json"), "utf8")).dependencies;
  for (const name of ["git", "python", "nvim", "jq", "sqlite", "numpy", "matplotlib", "git-http"]) {
    assert.equal(dependencies[`@daugasauron/dolly-package-${name}`], checkoutVersion, name);
  }
  // A skill of the project's own, with a script beside it.
  await mkdir(join(piApp, "public/skills/line-count"));
  await writeFile(join(piApp, "public/skills/line-count/SKILL.md"),
    "---\nname: line-count\ndescription: Counts the lines of a file. Use when asked how long a file is.\n---\nRun `slop ~/.pi/agent/skills/line-count/count.slop FILE`.\n");
  await writeFile(join(piApp, "public/skills/line-count/count.slop"), 'wc -l < "$1"\n');
  // The project as written, with the page's handle kept for the test and a file of its own in the workspace.
  const piMain = await readFile(join(piApp, "public/main.mjs"), "utf8");
  assert.ok(piMain.includes("await boot("));
  await writeFile(join(piApp, "public/main.mjs"), piMain.replace("await boot(", "window.dolly = await boot("));
  await mkdir(join(piApp, "public/workspace/notes"));
  await writeFile(join(piApp, "public/workspace/notes/deep sea.txt"), "the deepest trench\n");
  // The user's own colours, Pi's and the terminal's, and a C tool of their own as the
  // recipe's comment describes it.
  const theme = await readFile(join(piApp, "public/theme.json"), "utf8");
  assert.ok(theme.includes('"#f2d45c"') && theme.includes('"#262626"'));
  await writeFile(join(piApp, "public/theme.json"), theme.replace('"#f2d45c"', '"#0fa9e6"').replace('"#262626"', '"#102030"'));
  // init's recipe has no Save; this project adds it, as the README says.
  const written = await readFile(join(piApp, "Dollyfile-my-pi"), "utf8");
  assert.ok(!written.includes("REQUIRES HOST snapshot@0"), "init's recipe declares no Save");
  const recipe = written.replace("REQUIRES HOST input@0\n", "REQUIRES HOST input@0\nREQUIRES HOST snapshot@0\n").replace("\nENTRY ",
    "\nSOURCE ./tools/count-lines.c /tmp/count-lines.c\nSLOP cc /tmp/count-lines.c -o /usr/bin/count-lines\nEXPORTS TOOL count-lines\n\nENTRY ");
  await writeFile(join(piApp, "Dollyfile-my-pi"), recipe);
  await mkdir(join(piApp, "tools"));
  await writeFile(join(piApp, "tools/count-lines.c"),
    `#include <stdio.h>\nint main(void) { int c, n = 0; while ((c = getchar()) != EOF) n += c == '\\n'; printf("%d lines\\n", n); }\n`);
  const declaredByRecipe = [...recipe.matchAll(/^REQUIRES HOST (\S+)/gm)].map(([, name]) => name).toSorted();
  assert.ok(declaredByRecipe.includes("upload@0"), "init's recipe declares the module of Pi's upload tool");
  // The README's server, a plain one: no isolation headers, and a log line per request.
  const requested = [];
  const startSite = () => new Promise((resolveAddress, reject) => {
    const site = spawn("sh", ["-c", `exec ${serveCommand}`], { cwd: piApp, env: { ...process.env, PYTHONUNBUFFERED: "1" } });
    servers.push({ close: () => site.kill() });
    site.stdout.on("data", data => /(http:\/\/127\.0\.0\.1:\d+\/)/.test(data) && resolveAddress(/(http:\/\/127\.0\.0\.1:\d+\/)/.exec(data)[1]));
    site.stderr.on("data", data => requested.push(...String(data).split("\n").filter(Boolean)));
    site.once("exit", status => reject(new Error(`${serveCommand} exited with ${status}`)));
  });
  let piPage;
  // The steps the project's workflow runs, as init wrote them.
  const workflowRuns = [...(await readFile(join(piApp, ".github/workflows/my-pi.yml"), "utf8")).matchAll(/^ {6}- run: (.*)$/gm)].map(([, run]) => run);
  assert.deepEqual(workflowRuns.map(run => run.split(" ").slice(0, 2).join(" ")), ["npm ci", "npx playwright-core", "npx dolly-build"]);
  assert.ok(workflowRuns[2].endsWith(" --browser chromium"));
  // The folder of a site's version, named by what it holds; two builds of an image differ in its files' times.
  const versionOf = async site => (await readdir(site)).find(name => versionFolder.test(name));
  const siteFiles = async site => (await readdir(site, { recursive: true, withFileTypes: true })).filter(entry => entry.isFile())
    .map(entry => join(entry.parentPath, entry.name).slice(site.length).replace(/^\/[0-9a-f]{16}\//, "/VERSION/")).filter(path => !path.startsWith("/image/dist/packs/")).sort();

  // A project made at an older version: dolly-build at the new one, then add, which installs
  // the project's packages at it and writes the pin a row lost. As in a project of 0.1.5, whose
  // pi-dolly had no upload tool, the recipe and the project lack upload@0: add brings both back.
  // As in a project of 0.1.10, whose terminal came with Pi's packages, the project lacks the
  // terminal's package, which only the display@0 its recipe declares asks for, and Git's, which only a row names: add installs both.
  const oldApp = join(work, "old-app");
  await mkdir(oldApp);
  await npm(oldApp, "npm init --yes");
  await npm(oldApp, `npm install --save-exact @daugasauron/dolly-build@${checkoutVersion}-rc.0`);
  // It names no model provider: the recipe has no HTTP row, and init says how to add one. A provider's
  // rows come with add, once, in place for the build to read.
  assert.match((await npm(oldApp, "npx dolly-build init my-pi git")).stdout, /^It may ask no model yet: npx dolly-build add my-pi --model anthropic .*$/m);
  const pinned = await readFile(join(oldApp, "Dollyfile-my-pi"), "utf8");
  assert.doesNotMatch(pinned, /^HTTP |__/m);
  for (const again of ["", " --model openrouter"]) await npm(oldApp, `npx dolly-build add my-pi --model openrouter${again}`);
  const openrouter = ["chat/completions authorization", "messages x-api-key"].map(rest => `HTTP POST https://openrouter.ai/api/v1/${rest}`);
  const asking = inspectDollyfile(await readFile(join(oldApp, "Dollyfile-my-pi"), "utf8"));
  assert.deepEqual(asking.source.split("\n").filter(line => line.startsWith("HTTP ")), openrouter);
  assert.equal(asking.source.replace(`${openrouter.join("\n")}\n`, ""), pinned);
  await writeFile(join(oldApp, "Dollyfile-my-pi"), pinned.replace(/(Dollyfile-git) [0-9a-f]{64}/, `$1 ${"0".repeat(64)}`)
    .replace("REQUIRES HOST upload@0\n", ""));
  await npm(oldApp, "npm uninstall @daugasauron/dolly-host-upload @daugasauron/dolly-package-display @daugasauron/dolly-package-git");
  await npm(oldApp, `npm install --save-exact @daugasauron/dolly-build@${checkoutVersion}`);
  await npm(oldApp, "npx dolly-build add my-pi");
  assert.equal(await readFile(join(oldApp, "Dollyfile-my-pi"), "utf8"), pinned);
  const upgraded = JSON.parse(await readFile(join(oldApp, "package.json"), "utf8")).dependencies;
  assert.ok(upgraded["@daugasauron/dolly-host-upload"], "add installs the host module a package declares since");
  assert.ok(upgraded["@daugasauron/dolly-package-display"], "add installs the terminal for the display@0 the recipe declares");
  assert.ok(upgraded["@daugasauron/dolly-package-git"], "add installs the package of a row the recipe has");
  for (const [name, version] of [["@daugasauron/dolly", checkoutVersion], ...Object.entries(upgraded)]) {
    assert.equal(version, checkoutVersion, name);
    assert.equal(JSON.parse(await readFile(join(oldApp, "node_modules", name, "package.json"), "utf8")).version, checkoutVersion, name);
  }
  // The guide's page, which also keeps the handle for the test; the same page
  // with every other device module, a policy and files; and one that lacks upload@0.
  const page = blocks("html")[0].replace("const dolly = await boot(", "const dolly = window.dolly = await boot(");
  await writeFile(join(app, "index.html"), page);
  const options = 'document.querySelector("#dolly"), { images, image, modules }';
  assert.ok(page.includes(options), "the guide's page calls boot() as the test expects");
  const extended = page.replace(options, `document.querySelector("#dolly"), { images, image, modules: [...modules,
    ...["nena", "http"].map(name => new URL(\`./node_modules/@daugasauron/dolly/host/\${name}/module.json\`, location.href).href),
    ...["gpu", "microphone", "touch"].map(name => new URL(\`./node_modules/@daugasauron/dolly-host-\${name}/module.json\`, location.href).href)],
    http: { policy: { rules: [{ origin: location.origin, pathPrefix: "/allowed/", methods: ["GET"] }] } },
    files: { "/home/dolly/.pi/agent/AGENTS.md": "Answer in French.\\n", "/etc/bytes": new Uint8Array([104, 105, 10]) } }`);
  await writeFile(join(app, "devices.html"), extended);
  await writeFile(join(app, "lacking.html"), page.replace(options,
    'document.querySelector("#dolly"), { images, image, modules: modules.filter(url => !url.includes("/dolly-host-upload/")) }'));
  // Two image directories' indexes, of one row each.
  for (const [directory, words] of [["allowed", "fetched through the policy"], ["refused", "a program never sees this"]]) {
    await mkdir(join(app, directory));
    await writeFile(join(app, directory, "amy-index.txt"), `note /v${checkoutVersion}/Dollyfile-note ${"0".repeat(64)} ${words}\n`);
  }

  // python-data's project: the install line and the FROM row of the package's README,
  // its page, and a site of the project's own image, built on it below, whose page is
  // the guide's importing the site's runtime and image.
  const dataReadme = execFileSync("tar", ["-xzOf", join(process.env.DOLLY_NPM_OFFLINE,
    published.get("@daugasauron/dolly-image-python-data").file), "package/README.md"], { encoding: "utf8" });
  // A package index of the test's own: no CORS headers, a project page one redirect
  // away, and the wheel it names, built here; and a proxy before it, as a CI runner's.
  const wheel = join(work, "dolly_sample-1.0-py3-none-any.whl");
  execFileSync("python3", ["-I", "-c", `import sys, zipfile
info = "dolly_sample-1.0.dist-info/"
with zipfile.ZipFile(sys.argv[1], "w") as wheel:
    wheel.writestr("dolly_sample/__init__.py", "VALUE = 'DOLLY-SAMPLE'\\n")
    wheel.writestr(info + "METADATA", "Metadata-Version: 2.1\\nName: dolly-sample\\nVersion: 1.0\\n")
    wheel.writestr(info + "WHEEL", "Wheel-Version: 1.0\\nGenerator: dolly\\nRoot-Is-Purelib: true\\nTag: py3-none-any\\n")
    wheel.writestr(info + "RECORD", "".join(name + ",,\\n" for name in ["dolly_sample/__init__.py", info + "METADATA", info + "WHEEL", info + "RECORD"]))`, wheel]);
  const wheelBytes = await readFile(wheel), indexed = [], proxied = [];
  const index = await listen(createServer((request, response) => {
    indexed.push(request.url);
    if (request.url === "/simple/dolly-sample/") return response.writeHead(302, { location: "/project/dolly-sample/" }).end();
    if (request.url === "/project/dolly-sample/") return response.writeHead(200, { "content-type": "text/html" }).end(
      `<a href="/files/dolly_sample-1.0-py3-none-any.whl#sha256=${createHash("sha256").update(wheelBytes).digest("hex")}">wheel</a>`);
    if (request.url === "/files/dolly_sample-1.0-py3-none-any.whl") return response.writeHead(200).end(wheelBytes);
    response.writeHead(404).end();
  }));
  const indexProxy = await listen(createServer().on("connect", (request, socket) => {
    proxied.push(request.url);
    const [host, port] = request.url.split(":"), upstream = connect(Number(port), host, () => {
      socket.write("HTTP/1.1 200 Connection Established\r\n\r\n");
      upstream.pipe(socket).on("error", () => {});
      socket.pipe(upstream);
    });
    for (const end of [upstream, socket]) end.on("error", () => { upstream.destroy(); socket.destroy(); });
  }));
  servers.push(index, indexProxy);
  const dataApp = join(work, "data-app");
  await mkdir(join(dataApp, "public"), { recursive: true });
  await npm(dataApp, "npm init --yes");
  await npm(dataApp, `${/```sh\n([\s\S]*?)```/.exec(dataReadme)[1].trim()} @daugasauron/dolly-build`);
  await writeFile(join(dataApp, "Dollyfile-my-data"), ["DOLLY 8", "APPLICATION my-data",
    ...declared("python-data").map(host => `REQUIRES HOST ${host}`), /^FROM .*$/m.exec(dataReadme)[0],
    "FILE /home/dolly/mean.py", "    import numpy, pandas", "    print('MEAN', pandas.Series(numpy.arange(10)).mean())",
    "SLOP python /home/dolly/mean.py > /home/dolly/mean.txt", "FILE /home/dolly/mean.txt",
    `SLOP pip install --disable-pip-version-check --no-cache-dir --index-url ${origin(index)}/simple/ --trusted-host 127.0.0.1 dolly-sample`,
    "FOLDER /usr/lib/python3.14/site-packages",
    "SLOP python -c 'import dolly_sample; print(dolly_sample.VALUE)' > /home/dolly/sample.txt", "FILE /home/dolly/sample.txt",
    "ENTRY /bin/foreground -i /bin/slop /etc/dolly/init.slop", ""].join("\n"));
  // A recipe that starts FROM an image and lacks a module the image declares, as one written
  // for an older version of the image: add declares it and installs its package.
  const dataRecipe = await readFile(join(dataApp, "Dollyfile-my-data"), "utf8");
  assert.ok(dataRecipe.includes("REQUIRES HOST upload@0\n"));
  await writeFile(join(dataApp, "Dollyfile-my-data"), dataRecipe.replace("REQUIRES HOST upload@0\n", ""));
  await npm(dataApp, "npm uninstall @daugasauron/dolly-host-upload");
  await npm(dataApp, "npx dolly-build add my-data");
  assert.match(await readFile(join(dataApp, "Dollyfile-my-data"), "utf8"), /^REQUIRES HOST upload@0$/m);
  assert.ok(existsSync(join(dataApp, "node_modules/@daugasauron/dolly-host-upload/module.json")));
  await writeFile(join(dataApp, "index.html"), page.replace("./node_modules/@daugasauron/dolly-image-default/index.mjs",
    "./node_modules/@daugasauron/dolly-image-python-data/index.mjs"));
  await writeFile(join(dataApp, "public/index.html"), page.replace("./node_modules/@daugasauron/dolly/page/browser.mjs", "./dolly/page/browser.mjs")
    .replace("./node_modules/@daugasauron/dolly-image-default/index.mjs", "./image/index.mjs"));

  // The README alone, by somebody in a folder of another project: its first command makes the project's own
  // folder and leaves the other as it was; the example's files are its blocks that name one.
  const readme = await readFile(resolve(projectDir, "README.md"), "utf8"), own = readme.slice(readme.indexOf("## A sandbox of your own"));
  const [[firstWay, , startLine], [agentsInit], [buildLine, checkLine], [exampleInit]] = [...own.matchAll(/```sh\n([\s\S]*?)```/g)].map(([, text]) => text.trim().split("\n"));
  const other = join(work, "other"), otherManifest = '{ "name": "other" }\n';
  await mkdir(join(other, "deep"), { recursive: true });
  await writeFile(join(other, "package.json"), otherManifest);
  assert.match((await npm(join(other, "deep"), firstWay)).stdout, /cd my-agent\n +npm start /);
  assert.equal(startLine, "npm start");
  assert.ok(JSON.parse(await readFile(join(other, "deep/my-agent/package.json"), "utf8")).scripts.start);
  assert.deepEqual(await readdir(join(other, "deep")), ["my-agent"]);
  // What the README tells an agent to begin with.
  const asked = join(work, "asked");
  await mkdir(asked);
  await npm(asked, agentsInit);
  assert.match(await readFile(join(asked, "my-agent/Dollyfile-my-agent"), "utf8"), /^INSTALL \S*Dollyfile-sqlite /m);
  // The example's model, which asks for a command and then answers, and its API.
  const modelAsked = [], crossOrigin = { "access-control-allow-origin": "*", "access-control-allow-headers": "*" };
  const [model, api] = await Promise.all([listen(createServer(async (request, response) => {
    if (request.method === "OPTIONS") return response.writeHead(204, crossOrigin).end();
    const chunks = [];
    for await (const chunk of request) chunks.push(chunk);
    const asked = JSON.parse(Buffer.concat(chunks)), told = asked.messages.at(-1).role === "tool";
    modelAsked.push(asked);
    const command = `cat /workspace/CHANGES.txt; ${/`(curl [^`]+)`/.exec(notes.get("public/skills/kestrel-api/SKILL.md"))[1]}`;
    const delta = told ? { role: "assistant", content: "Notes written." }
      : { role: "assistant", tool_calls: [{ index: 0, id: "call", type: "function", function: { name: "bash", arguments: JSON.stringify({ command }) } }] };
    response.writeHead(200, { ...crossOrigin, "content-type": "text/event-stream" }).end([{ delta, finish_reason: null },
      { delta: {}, finish_reason: told ? "stop" : "tool_calls" }].map(choice => `data: ${JSON.stringify({ id: "1", object: "chat.completion.chunk",
        model: asked.model, choices: [{ index: 0, ...choice }] })}\n\n`).join("") + "data: [DONE]\n\n");
  })), listen(createServer((request, response) => response.writeHead(200, { ...crossOrigin, "content-type": "application/json" })
    .end(request.url === "/v1/releases" ? '[{ "version": "4.2" }]' : "[]")))]);
  servers.push(model, api);
  const local = text => text.replaceAll("https://llm.example.com", origin(model)).replaceAll("https://api.example.com", origin(api));
  const notes = new Map([...own.matchAll(/^```\w+ (\S+)\n([\s\S]*?)^```$/gm)].map(([, file, text]) => [file, local(text)]));
  const notesApp = join(other, "deep/release-notes"), notesRecipe = join(notesApp, "Dollyfile-release-notes");
  await npm(join(other, "deep"), local(exampleInit));
  for (const [file, text] of notes) {
    await mkdir(join(notesApp, file, ".."), { recursive: true });
    await writeFile(join(notesApp, file), text);
  }
  assert.equal(await readFile(join(other, "package.json"), "utf8"), otherManifest);
  assert.deepEqual((await readdir(other)).sort(), ["deep", "package.json"]);
  const [allowed, ownProgram] = [...own.matchAll(/^```Dollyfile\n([\s\S]*?)^```$/gm)].map(([, text]) => local(text));
  const askFirst = local(/^```js\n([\s\S]*?)^```$/m.exec(own)[1]);
  await writeFile(notesRecipe, (await readFile(notesRecipe, "utf8")).replace(/^INSTALL /m, () => `${allowed}\nINSTALL `));
  // A file that holds what looks like a key stops the build, before anything is built.
  await writeFile(join(notesApp, "public/workspace/key.txt"), `${"sk-ant-"}${"0".repeat(24)}\n`);
  await assert.rejects(npm(notesApp, "npm run build"), error => /public\/workspace\/key\.txt:1: sk-ant-\.\.\. looks like a key/.test(error.stderr));
  await rm(join(notesApp, "public/workspace/key.txt"));

  const serve = (isolated, root = app) => listen(createServer(async (request, response) => {
    const path = join(root, decodeURIComponent(new URL(request.url, "http://x").pathname));
    try {
      const body = await readFile(path.endsWith("/") ? join(path, "index.html") : path);
      response.writeHead(200, { "content-type": mimeTypes.get(extname(path) || ".html") ?? "application/octet-stream",
        ...isolated ? isolationHeaders : {} });
      response.end(body);
    } catch { response.writeHead(404).end(); }
  }));
  const [isolated, plain, dataServer, dataSite, quietSite] = await Promise.all([serve(true), serve(false), serve(true, dataApp),
    serve(true, join(dataApp, "my-data")), serve(true, join(oldApp, "my-pi"))]);
  servers.push(isolated, plain, dataServer, dataSite, quietSite);
  // A host one path of which the project's recipe declares: it answers with CORS headers, as a
  // public API does, and says what it was asked.
  const declaredRequests = [];
  const declaredHost = await listen(createServer((request, response) => {
    declaredRequests.push(`${request.method} ${request.url}`);
    response.writeHead(200, { "access-control-allow-origin": "*", "content-type": "text/plain" }).end(`${request.method} ${request.url}\n`);
  }));
  servers.push(declaredHost);
  // A Git remote the recipe declares, served as a company's own forge serves one: Git's smart
  // HTTP, with CORS for the page, its preflights included.
  const gitRemote = createGitTransportFixture();
  const forge = await listen(createServer(async (request, response) => {
    response.setHeader("access-control-allow-origin", "*");
    if (request.method === "OPTIONS") return response.writeHead(204, { "access-control-allow-methods": "GET, POST",
      "access-control-allow-headers": request.headers["access-control-request-headers"] ?? "" }).end();
    if (!await gitRemote.serve(request, response, new URL(request.url, "http://forge"))) response.writeHead(404).end();
  }));
  servers.push(forge, { close: () => gitRemote.dispose() });
  const rows = await readFile(join(piApp, "Dollyfile-my-pi"), "utf8"), lastRow = rows.lastIndexOf("\nHTTP ");
  const rowEnd = rows.indexOf("\n", lastRow + 1);
  await writeFile(join(piApp, "Dollyfile-my-pi"), `${rows.slice(0, rowEnd)}\nHTTP GET ${origin(declaredHost)}/declared/*` +
    `\nHTTP GET POST ${origin(forge)}/fixture/git-transport/* git-protocol${rows.slice(rowEnd)}`);
  // An image that is kept is copied with its time, to the millisecond; one built again is a minute younger.
  const sameTime = (one, other) => Math.abs(one - other) < 1000;
  // What init's Pi says first: how to ask, or what is missing.
  const firstWords = /Ask for something, such as|No API key yet\. Type \/login|No model yet\. In the project/;
  const booted = async (tab, url, started = /dolly:[^\n]*\$\s*$/) => {
    const errors = [];
    tab.on("console", message => { if (message.type() === "error") errors.push(message.text()); });
    tab.on("pageerror", error => errors.push(error.message));
    await tab.goto(url);
    await tab.waitForFunction(() => ["ready", "failed"].includes(document.documentElement.dataset.dollyStatus),
      null, { timeout: 180_000 }).catch(async error => {
      const log = await tab.locator("#bootstrap-log").textContent({ timeout: 1000 }).catch(() => "no boot log");
      throw new Error(`${url} did not boot: ${log}\n${errors.join("\n")}`,
        { cause: error });
    });
    assert.equal(await tab.evaluate(() => document.documentElement.dataset.dollyStatus), "ready",
      await tab.locator("#bootstrap-log").textContent());
    await within(tab.evaluate(started => window.dolly.waitForInteractiveTerminal(new RegExp(started), "the program", 0),
      started.source), 120, `${started}`);
    return command => within(tab.evaluate(command => window.dolly.submit(command), command), 60, command);
  };
  const shows = (tab, pattern, what) => within(tab.evaluate(([source, what]) =>
    window.dolly.waitForInteractiveTerminal(new RegExp(source), what, 0), [pattern.source, what]), 120, what);
  const dollyBuild = (project, command, name) => npm(project, `${command} --browser ${name === "chromium" ? "chrome" : name}`);
  const git = (directory, ...words) => execFileSync("git", ["-c", "user.name=test", "-c", "user.email=test@example.com", ...words], { cwd: directory, stdio: "ignore" });
  for (const name of names) {
    const started = performance.now(), whole = name === names[0];
    // The browsers stand for the user's, whose own requests are their vendor's, not the
    // flow's: a proxy refuses them as dolly-build's does, and notes them apart.
    const proxy = { server: origin(refusal), bypass: "127.0.0.1" };
    const browser = await (name === "chromium"
      ? chromium.launch({ channel: "chrome", headless: true, args: ["--no-sandbox", "--disable-gpu"], proxy })
      : firefox.launch({ headless: true, firefoxUserPrefs: { "extensions.systemAddon.update.enabled": false }, proxy }));
    // What a page, its workers or its service worker ask for beyond the machine.
    const newPage = async () => {
      const opened = await browser.newPage();
      opened.context().on("request", request => {
        const url = new URL(request.url());
        if (/^https?:$/.test(url.protocol) && url.hostname !== "127.0.0.1") attempts.push(`page ${url.href}`);
      });
      return opened;
    };
    try {
      const tab = await newPage(), submit = await booted(tab, `${origin(isolated)}/`);
      assert.equal(await submit("echo npm-$((6 * 7))"), 0);
      assert.match(await tab.evaluate(() => window.dolly.visibleTerminalText()), /npm-42/);
      // An explicit check of the capability set: what default declares, no more, and
      // not nena@0, which the guide's page does not give: nothing can be enabled.
      assert.deepEqual((await tab.evaluate(() => window.dolly.hostModules)).sort(),
        declared("default").filter(value => value !== "nena@0"));
      assert.equal(await submit("! nena enable gpu 2> /tmp/refused && grep -q 'nena@0 is not in this session' /tmp/refused"), 0);
      // amy reads the image directory's index of what the image holds.
      assert.equal(await submit("amy list | grep -q '^ps  *installed '"), 0);

      const devices = await newPage(), run = await booted(devices, `${origin(isolated)}/devices.html`);
      for (const module of ["gpu@0", "microphone@0", "touch@0"]) {
        assert.equal(await run(`nena | grep -q '^${module}  *available '`), 0, `nena lists ${module}`);
      }
      // gpu@0 starts its part in the runtime Worker; without an adapter its OPEN fails.
      assert.equal(await run("nena enable gpu"), 0);
      assert.ok((await devices.evaluate(() => window.dolly.hostModules)).includes("gpu@0"));
      assert.equal(await run("nena disable gpu"), 0);
      assert.equal(await run("grep -qx 'Answer in French.' ~/.pi/agent/AGENTS.md && grep -qx hi /etc/bytes"), 0);
      // What leaves the page for the guest needs http@0 and passes the embedding's
      // policy: amy reads another directory's index only then, where a rule admits it.
      assert.equal(await run(`amy server ${origin(isolated)}/allowed/ && ! amy list`), 0);
      assert.equal(await run(`nena enable http && amy list | grep -q 'through the policy'`), 0);
      assert.equal(await run(`amy server ${origin(isolated)}/refused/ && ! amy list 2> /tmp/refused && ` +
        "grep -q 'policy does not admit' /tmp/refused && rm /etc/dolly/packages-server"), 0);

      const refusing = [[`${origin(isolated)}/lacking.html`, /upload@0 is unavailable/], [`${origin(plain)}/`, /cross-origin isolation/]];
      for (const [url, reason] of whole ? refusing : []) {
        const refused = await newPage();
        await refused.goto(url);
        await refused.waitForFunction(() => document.documentElement.dataset.dollyStatus === "failed", null, { timeout: 60_000 });
        assert.match(await refused.locator("#bootstrap-log").textContent(), reason);
        await refused.close();
      }
      // Each session holds its memory until its page closes: the builds below need it.
      for (const done of [tab, devices]) await done.close();

      // The project's site, built in this browser (after the first, from nothing again). Its
      // start script asks for the key; Pi then lists the skill and the extension and runs its command.
      // The guide's command finds a browser itself: this machine's Chrome.
      await rm(join(piApp, "site"), { recursive: true, force: true });
      const { stdout: summary } = await (name === "chromium" ? npm(piApp, buildCommand) : dollyBuild(piApp, buildCommand, name));
      // The build ends by saying what the site may reach: the recipe's rows.
      assert.match(summary, new RegExp(`lets the image make these requests and no other:\\n[\\s\\S]*\\n  GET ${origin(declaredHost)}/declared/\\*\\n`));
      if (whole) {
        // As CI builds it: the project committed, cloned, and the workflow's npm ci and build
        // lines run in the clone (the browser is the one under test, which is installed).
        const clone = join(work, "ci");
        git(piApp, "init", "-q");
        git(piApp, "add", "-A");
        git(piApp, "commit", "-q", "-m", "the project");
        git(work, "clone", "-q", piApp, clone);
        assert.ok(!existsSync(join(clone, "node_modules")) && !existsSync(join(clone, "site")) && existsSync(join(clone, "package-lock.json")));
        await npm(clone, workflowRuns[0]);
        await dollyBuild(clone, workflowRuns[2].replace(" --browser chromium", ""), name);
        assert.deepEqual(await siteFiles(join(clone, "site")), await siteFiles(join(piApp, "site")));
        await rm(clone, { recursive: true, force: true });
      }
      piPage ??= await startSite();
      const pi = await newPage();
      // Pi starts as it does anywhere, asking for no key.
      await booted(pi, piPage, firstWords);
      await shows(pi, /No API key yet\. Type \/login/, "what to do without a key");
      assert.equal(await pi.evaluate(() => crossOriginIsolated), true);
      assert.doesNotMatch(await pi.evaluate(() => window.dolly.visibleTerminalText()), /\[Skills\]|pi-key|Bash is not installed/, "Pi's own start text");
      // Enter takes the command menu's choice, so it waits for the menu to offer this one.
      await pi.keyboard.type("/network");
      await shows(pi, /List the requests/, "the menu");
      await pi.keyboard.press("Enter");
      await shows(pi, /HTTP POST https:\/\/api\.anthropic\.com\/v1\/messages x-api-key/, "/network");
      assert.deepEqual((await pi.evaluate(() => window.dolly.hostModules)).sort(), declaredByRecipe);
      // Ctrl+D leaves Pi for the shell: the instructions, the tools, Git, Python with NumPy and
      // Matplotlib and the workspace are there, and the page admits what the recipe declares alone.
      await pi.keyboard.press("Control+d");
      await shows(pi, /Pi exited; this is a Slop shell\.[\s\S]*\ndolly:[^\n]*\$\s*$/, "the shell");
      const shell = command => within(pi.evaluate(command => window.dolly.submit(command), command), 120, command);
      assert.equal(await shell("grep -q 'coding agent' ~/.pi/agent/AGENTS.md && command -v todo > /dev/null"), 0);
      const declaredAt = `${origin(declaredHost)}/declared/a`;
      assert.equal(await shell(`test "$(curl -fsS ${declaredAt})" = 'GET /declared/a'`), 0, "the declared request");
      for (const [command, what] of [[`${origin(declaredHost)}/other`, "another path"], [`-X POST --data x ${declaredAt}`, "another method"],
        ["https://example.com", "another host"]]) assert.equal(await shell(`curl -fsS ${command} > /dev/null`), 9, what);
      assert.deepEqual(declaredRequests.splice(0), ["GET /declared/a"]);
      // The provider the project named may be asked, which the test's proxy ends, and no other.
      const model = "api.anthropic.com", post = address => shell(`curl -sS -X POST --data x https://${address} > /dev/null`);
      assert.equal(await post("openrouter.ai/api/v1/chat/completions"), 9, "a provider the recipe does not name");
      assert.ok(!vendors.has(`${model}:443`));
      assert.notEqual(await post(`${model}/v1/messages`), 9, "the provider the recipe names");
      assert.ok(vendors.delete(`${model}:443`), "the request to the named provider left the page");
      attempts.splice(0, attempts.length, ...attempts.filter(attempt => attempt !== `page https://${model}/v1/messages`));
      // The site holds every file its page asked for.
      const asked = () => assert.deepEqual(requested.filter(line => / 404 /.test(line)), []);
      if (!whole) {
        asked();
        console.log(`npm packages: ${name} passed in ${((performance.now() - started) / 1000).toFixed(1)}s`);
        continue;
      }
      // The command of Pi's upload tool shows the site's dialog. Keys typed as it comes do not open the browser's
      // (upload-keys-browser.mjs), a click after a moment does, and Escape cancels.
      const uploads = pi.locator("#file-upload[open]");
      let opened = 0;
      pi.on("filechooser", () => { opened++; });
      const chosen = shell("upload /tmp/by-click");
      await uploads.waitFor({ timeout: 60_000 });
      for (const key of ["Enter", "Space", "Tab", "Enter"]) await pi.keyboard.press(key);
      await pi.waitForTimeout(1000);
      assert.equal(opened, 0, "keys opened the browser's file dialog");
      const [chooser] = await Promise.all([pi.waitForEvent("filechooser", { timeout: 10_000 }), uploads.locator("input").click()]);
      await chooser.setFiles({ name: "note.txt", mimeType: "text/plain", buffer: Buffer.from("chosen") });
      assert.equal(await chosen, 0);
      assert.equal(await shell("grep -qx chosen /tmp/by-click"), 0);
      const uploading = shell("upload /tmp/chosen");
      await uploads.waitFor({ timeout: 60_000 });
      await pi.keyboard.press("Escape");
      assert.equal(await uploading, 1);
      assert.equal(await shell("grep -q '#0fa9e6' ~/.pi/agent/themes/dolly.json && grep -q '\"theme\": \"dolly\"' ~/.pi/agent/settings.json"), 0);
      assert.deepEqual(await pi.evaluate(async () => [...(await window.dolly.frame()).data.subarray(0, 3)]), [0x10, 0x20, 0x30],
        "the terminal's background is theme.json's");
      assert.equal(await shell("test \"$(printf 'a\\nb\\n' | count-lines)\" = '2 lines'"), 0);
      assert.equal(await shell("git --version > /dev/null"), 0);
      assert.equal(await shell("test \"$(echo '[1,2]' | jq -c 'map(. * 2)')\" = '[2,4]' && test \"$(sqlite3 :memory: 'select 6 * 7')\" = 42"), 0);
      assert.equal(await shell("test \"$(slop ~/.pi/agent/skills/line-count/count.slop /workspace/README.md)\" -gt 0"), 0);
      // Neovim on the terminal: a line typed into a new file and written.
      await pi.keyboard.type("nvim /tmp/note.txt\n");
      await shows(pi, /note\.txt/, "Neovim");
      await pi.keyboard.type("iwritten in neovim");
      await pi.keyboard.press("Escape");
      await pi.keyboard.type(":wq\n");
      await shows(pi, /\ndolly:[^\n]*\$\s*$/, "the shell after Neovim");
      assert.equal(await shell("grep -qx 'written in neovim' /tmp/note.txt"), 0);
      assert.equal(await shell(String.raw`python -c 'import numpy, matplotlib.pyplot as plot; plot.plot(numpy.arange(4) ** 2); ` +
        String.raw`plot.savefig("/tmp/squares.png"); assert open("/tmp/squares.png", "rb").read(4) == b"\x89PNG"'`), 0);
      assert.equal(await shell("grep -q 'deepest trench' '/workspace/notes/deep sea.txt' && test -f /workspace/README.md"), 0);
      // Git clones from the remote the recipe declares, and pushes to it.
      const remote = `${origin(forge)}/fixture/git-transport/repo`, pushed = "refs/heads/from-the-page";
      assert.equal(await shell(`git clone ${remote} /tmp/remote && test "$(git -C /tmp/remote rev-parse HEAD)" = ${gitRemote.second}`), 0, "git clone");
      assert.equal(await shell(`cd /tmp/remote && echo pushed > pushed.txt && git add pushed.txt && ` +
        `git -c user.name=test -c user.email=test@example.com commit -qm pushed && git push origin HEAD:${pushed} && ` +
        `test "$(git ls-remote origin ${pushed} | cut -f1)" = "$(git rev-parse HEAD)"`), 0, "git push");
      // Save names the session in the address; a reload there opens it as it was, the
      // workspace edit kept rather than the page's files written over it.
      assert.equal(await shell("echo 'kept by the save' >> /workspace/README.md"), 0);
      assert.equal(await within(pi.evaluate(() => window.dolly.saveSession("kept")), 60, "the save"), "kept");
      assert.equal(await pi.evaluate(() => getComputedStyle(document.querySelector("#session-dialog")).color), "rgb(232, 227, 215)",
        "the dialog that saves is written in theme.json's text colour");
      const savedAt = new URL(pi.url());
      assert.equal(savedAt.searchParams.get("session"), "kept");
      await booted(pi, savedAt.href, firstWords);
      await pi.keyboard.press("Control+d");
      await shows(pi, /Pi exited; this is a Slop shell\.[\s\S]*\ndolly:[^\n]*\$\s*$/, "the restored shell");
      assert.equal(await shell("grep -q 'kept by the save' /workspace/README.md"), 0);
      // The plain address opens the newest save. A name nothing was saved as is said to be one, in a fresh start.
      const saveLine = pattern => pi.locator("#saves").filter({ hasText: pattern }).waitFor({ timeout: 60_000 });
      await booted(pi, new URL("?", savedAt).href, firstWords);
      await saveLine(/Opened kept\./);
      await booted(pi, new URL("?session=gone", savedAt).href, firstWords);
      await saveLine(/Nothing is saved as gone in this browser/);
      // Before a first save the page says what it holds, and saves nothing until answered.
      await pi.locator("#saves > button").click();
      await saveLine(/a key typed into \/login/);
      await pi.getByRole("button", { name: "No", exact: true }).click();
      await saveLine(/Nothing is saved as gone in this browser/);
      assert.equal(await pi.evaluate(() => window.dolly.sessionName ?? null), null);
      // Lines sent while Pi starts, which it refuses by itself, are run in their order once it is ready.
      await pi.goto(new URL("?new", savedAt).href);
      await pi.waitForFunction(() => document.documentElement.dataset.dollyStatus === "ready", null, { timeout: 180_000 });
      for (const line of ["! echo early-$((6*7))", "! echo later-$((6*7))"]) {
        await pi.keyboard.type(line);
        await pi.keyboard.press("Enter");
      }
      await shows(pi, /early-42[\s\S]*later-42/, "the lines sent while Pi starts");
      await booted(pi, new URL("?recover=kept", savedAt).href, firstWords);
      await pi.keyboard.press("Control+d");
      await shows(pi, /Pi exited; this is a Slop shell\.[\s\S]*\ndolly:[^\n]*\$\s*$/, "the shell of the fresh start");
      assert.equal(await shell("grep -q 'kept by the save' /workspace/recovered-kept/workspace/README.md && ! grep -q 'kept by the save' /workspace/README.md"), 0);
      await saveLine(/The files saved as kept are in \/workspace\/recovered-kept\./);
      // A change to the workspace alone: the build keeps the image and writes the page's files.
      const site = join(piApp, "site"), version = await versionOf(site), snapshot = join(site, version, "image/dist/dolly-my-pi-system-snapshot.json"), before = (await stat(snapshot)).mtimeMs;
      await writeFile(join(piApp, "public/workspace/later.txt"), "added after the build\n");
      await dollyBuild(piApp, buildCommand, name);
      assert.ok(sameTime((await stat(snapshot)).mtimeMs, before));
      assert.equal(await versionOf(site), version, "a file of the workspace alone gives no new version");
      assert.ok(JSON.parse(await readFile(join(piApp, "site/workspace.json"), "utf8")).includes("later.txt"));
      await rm(join(piApp, "public/workspace/later.txt"));
      asked();
      await pi.close();

      // The project whose init named no provider: the same agent, which may ask none.
      assert.match((await dollyBuild(oldApp, "npx dolly-build Dollyfile-my-pi my-pi", name)).stdout, /no request: the recipe declares no HTTP row/);
      const quiet = await newPage();
      await booted(quiet, `${origin(quietSite)}/`, firstWords);
      await shows(quiet, /No model yet\./, "what to do without a model");
      await quiet.keyboard.press("Control+d");
      await shows(quiet, /Pi exited; this is a Slop shell\.[\s\S]*\ndolly:[^\n]*\$\s*$/, "the shell");
      const refusedModel = `curl -sS -X POST --data x https://${model}/v1/messages > /dev/null`;
      assert.equal(await within(quiet.evaluate(command => window.dolly.submit(command), refusedModel), 120, refusedModel), 9);
      await quiet.close();

      // The README's example, all of its files as they are there but for the two addresses. Pi reads
      // the instructions and the skill at each load: other ones take effect with the image kept.
      // npm start serves the site and builds it again when a file changes.
      await npm(notesApp, buildLine);
      const notesSite = join(notesApp, "site");
      const imageOf = async () => (await stat(join(notesSite, await versionOf(notesSite), "image/dist/dolly-release-notes-system-snapshot.json"))).mtimeMs;
      const imageBuilt = await imageOf(), notesStart = spawn("sh", ["-c", `exec ${startLine} -- 8099 --browser ${name === "chromium" ? "chrome" : name}`],
        { cwd: notesApp, env: environment, detached: true });
      servers.push({ close: () => { try { process.kill(-notesStart.pid); } catch {} } });
      let said = "";
      for (const stream of [notesStart.stdout, notesStart.stderr]) stream.on("data", text => { said += text; });
      const says = pattern => within((async () => { while (!pattern.test(said)) await new Promise(later => setTimeout(later, 100)); })(), 60, `npm start: ${pattern}`);
      await says(/:8099\//);
      // What the README gives an agent to see that its work is right: 0 where the model answers, and not without one.
      const checkIn = `${checkLine} -- --browser ${name === "chromium" ? "chrome" : name}`;
      assert.match((await npm(notesApp, checkIn)).stdout, /Ask for something[\s\S]*the sandbox started/);
      assert.match((await npm(notesApp, `${checkIn} --ask "Write the notes."`)).stdout, /Notes written\.[\s\S]*the agent answered/);
      await assert.rejects(npm(oldApp, `npx dolly-build check my-pi --browser ${name === "chromium" ? "chrome" : name} --ask "Hello"`), error => /the agent did not answer/.test(error.stderr));
      for (const instructions of [notes.get("public/agent/AGENTS.md"), "You write poems about releases.\n"]) {
        if (instructions !== await readFile(join(notesApp, "public/agent/AGENTS.md"), "utf8")) {
          said = "";
          await writeFile(join(notesApp, "public/agent/AGENTS.md"), instructions);
          // From here on the page asks the person first, by the README's lines.
          const main = join(notesApp, "public/main.mjs");
          await writeFile(main, (await readFile(main, "utf8")).replace("const { boot }", () => `${askFirst}const { boot }`));
          await says(/built again: reload the page/);
        }
        assert.ok(sameTime(await imageOf(), imageBuilt), "other instructions, and another page, keep the image");
        const writing = await newPage(), questions = [];
        writing.on("dialog", dialog => { questions.push(dialog.message()); return questions.length > 1 ? dialog.dismiss() : dialog.accept(); });
        await booted(writing, "http://127.0.0.1:8099/", firstWords);
        await shows(writing, /Ask for something/, "what to do with a model");
        modelAsked.length = 0;
        await writing.keyboard.type("Write the notes of the next version.");
        await writing.keyboard.press("Enter");
        await shows(writing, /Notes written\./, "the model's answer");
        assert.equal(modelAsked.length, 2, "the question, then what the tool said");
        const [first, second] = modelAsked, system = JSON.stringify(first.messages);
        assert.ok(system.includes(instructions.split("\n")[0]) && system.includes("kestrel-api") && first.model === "our-model");
        assert.match(JSON.stringify(second.messages.at(-1)), /drafts: keep them[\s\S]*4\.2/, "the workspace's file, and the version the API names");
        const releases = `${origin(api)}/v1/releases`, asks = instructions === notes.get("public/agent/AGENTS.md") ? [] : [`May the sandbox ask GET ${releases}?`];
        assert.deepEqual(questions, asks);
        if (asks.length) {
          await writing.keyboard.press("Control+d");
          await shows(writing, /Pi exited; this is a Slop shell\.[\s\S]*\$\s*$/, "the shell");
          assert.equal(await within(writing.evaluate(command => window.dolly.submit(command), `curl -s ${releases} | grep -qx 'The person refused this request.'`), 60, "a refused question"), 0);
        }
        await writing.close();
      }
      process.kill(-notesStart.pid);

      // The same project with saves, whose page asks about them at its start.
      await writeFile(notesRecipe, (await readFile(notesRecipe, "utf8")).replace("REQUIRES HOST input@0\n", "REQUIRES HOST input@0\nREQUIRES HOST snapshot@0\n"));
      const notesPage = join(notesApp, "public/index.html");
      await writeFile(notesPage, (await readFile(notesPage, "utf8")).replace('<footer id="saves"', '<footer id="saves" data-ask'));
      await npm(notesApp, buildLine);
      const keptSite = await serve(true, notesSite), keeping = await newPage();
      servers.push(keptSite);
      keeping.on("dialog", dialog => dialog.accept());
      const saveSays = (page, pattern) => page.locator("#saves").filter({ hasText: pattern }).waitFor({ timeout: 120_000 });
      const press = words => keeping.getByRole("button", { name: words, exact: true }).click();
      const until = async (done, what) => within((async () => { while (!await done()) await new Promise(later => setTimeout(later, 200)); })(), 120, what);
      const question = async () => {
        const before = modelAsked.length;
        await keeping.keyboard.type("Write the notes of the next version.");
        await keeping.keyboard.press("Enter");
        await until(() => modelAsked.length >= before + 2, "the model's answer");
      };
      // The saves of each version of Dolly: { [version]: { [name]: updatedAt } }. First, the newest one is written once more,
      // as another tab or, under that name, an earlier version of Dolly would have left it.
      const savesOf = (change = {}) => keeping.evaluate(async ({ as, by, name, after = 1 }) => {
        const opened = database => new Promise((done, failed) => Object.assign(indexedDB.open(database, 1), { onsuccess: event => done(event.target.result),
          onerror: failed, onupgradeneeded: event => event.target.result.createObjectStore("sessions", { keyPath: "name" }) }));
        const run = async (database, mode, work) => {
          const store = await opened(database), active = store.transaction("sessions", mode), request = work(active.objectStore("sessions"));
          await new Promise((done, failed) => Object.assign(active, { oncomplete: done, onabort: failed }));
          store.close();
          return request.result;
        };
        const databases = async () => (await indexedDB.databases()).map(({ name }) => name).filter(name => name.startsWith("dolly-sessions-v")), older = "dolly-sessions-v0.0.1";
        if (as) {
          const ours = (await databases()).find(database => database !== older), [save] = await run(ours, "readonly", saves => saves.getAll());
          await run(by === "earlier" ? older : ours, "readwrite", saves => saves.put({ ...save, name: name ?? save.name, updatedAt: save.updatedAt + after }));
        }
        const all = {};
        for (const database of await databases()) all[database === older ? "earlier" : "ours"] = Object.fromEntries((await run(database, "readonly", saves => saves.getAll())).map(save => [save.name, save.updatedAt]));
        return all;
      }, change);
      const saved = /Saved as release-notes, in this browser\./;
      await booted(keeping, `${origin(keptSite)}/`, firstWords);
      await saveSays(keeping, /a key typed into \/login/);
      await press("Save after each answer");
      await saveSays(keeping, saved);
      const firstSave = (await savesOf()).ours["release-notes"];
      await question();
      await until(async () => (await savesOf()).ours["release-notes"] > firstSave, "a save after the answer, which nobody pressed for");
      await saveSays(keeping, saved);
      // Another tab saved meanwhile, and the person keeps that save: this page's own next one is not made, and it says so.
      await savesOf({ as: "another tab" });
      await press("Save");
      const whose = keeping.locator(".dolly-ask[open]").filter({ hasText: /saved from another tab/ });
      await whose.getByRole("button", { name: "Cancel" }).click({ timeout: 120_000 });
      await question();
      await saveSays(keeping, /Not saved: .*saved from another tab.*not tried again before you press Save\. Stop saving by itself Delete this save/);
      await press("Save");
      await whose.getByRole("button", { name: "Replace" }).click({ timeout: 120_000 });
      await saveSays(keeping, saved);
      // A save an earlier version of Dolly made after this one's newest is named; Delete takes a save out of every version's.
      await savesOf({ as: "spring", by: "earlier", name: "spring", after: 3_600_000 });
      await booted(keeping, `${origin(keptSite)}/`, /Notes written\.|Ask for something/);
      await saveSays(keeping, /Opened release-notes\. An earlier version of Dolly saved spring after it\./);
      await savesOf({ as: "release-notes", by: "earlier" });
      await savesOf({ as: "winter", name: "winter" });
      await press("Delete this save");
      await saveSays(keeping, /release-notes is deleted\. Still saved here: spring, winter\. Delete spring Delete winter/);
      await press("Delete winter");
      await saveSays(keeping, /winter is deleted\. Still saved here: spring\./);
      assert.deepEqual(Object.fromEntries(Object.entries(await savesOf()).map(([version, saves]) => [version, Object.keys(saves)])), { ours: [], earlier: ["spring"] });
      // With no save of this version's the plain address takes the files of the earlier version's newest.
      await booted(keeping, `${origin(keptSite)}/`, firstWords);
      await saveSays(keeping, /The files an earlier version of Dolly saved as spring are in \/workspace\/recovered-spring\. A key typed into \/login may be among them\./);
      await press("Delete that save");
      await saveSays(keeping, /spring is deleted\. Nothing here is saved\./);
      assert.deepEqual(await savesOf(), { ours: {}, earlier: {} });
      await keeping.close();
      // Where the browser refuses the page its storage, the sandbox starts, and the line says that nothing can be saved.
      const refusedStorage = await newPage();
      await refusedStorage.addInitScript(() => { for (const store of ["localStorage", "sessionStorage", "indexedDB"]) {
        Object.defineProperty(window, store, { get() { throw new DOMException("refused", "SecurityError"); } });
      } });
      await booted(refusedStorage, `${origin(keptSite)}/`, firstWords);
      await saveSays(refusedStorage, /nothing here can be saved/);
      await refusedStorage.close();

      // Each example of the packages' READMEs (config/npm-examples.md), in a sandbox that has them all.
      if (whole) {
        const papers = join(other, "deep/papers");
        await npm(join(other, "deep"), "npx -y @daugasauron/dolly-build init papers typst poppler duckdb imagemagick zip cc");
        const recipe = join(papers, "Dollyfile-papers"), below = "EXPORTS TOOL todo\n";
        await writeFile(recipe, (await readFile(recipe, "utf8")).replace(below, () => `${below}\n${ownProgram}`));
        await writeFile(join(papers, "tide.c"), '#include <stdio.h>\nint main(void) { puts("high tide at 6"); }\n');
        await dollyBuild(papers, "npm run build --", name);
        const papersSite = await serve(true, join(papers, "site"));
        servers.push(papersSite);
        const paper = await newPage();
        await booted(paper, `${origin(papersSite)}/`, firstWords);
        await paper.keyboard.press("Control+d");
        await shows(paper, /Pi exited; this is a Slop shell\.[\s\S]*\$\s*$/, "the shell");
        const examples = await readFile(resolve(projectDir, "config/npm-examples.md"), "utf8");
        for (const [, of, block] of examples.matchAll(/^## (\S+)\n\n```sh\n([\s\S]*?)^```$/gm)) for (const line of block.trim().split("\n")) {
          assert.equal(await within(paper.evaluate(line => window.dolly.submit(line), line), 120, line), 0, `${of}: ${line}`);
        }
        const right = "pdftotext report.pdf - | grep -q 'Rain in Tokyo: 17 mm' && pdftotext hello.pdf - | grep -q こんにちは && " +
          "identify large.png | grep -q 140x92 && cmp opened/rain.csv rain.csv";
        assert.equal(await within(paper.evaluate(line => window.dolly.submit(line), right), 60, right), 0, "what the examples made");
        assert.equal(await within(paper.evaluate(line => window.dolly.submit(line), "tide | grep -qx 'high tide at 6'"), 60, "tide"), 0, "the README's program in C");
        await paper.close();
      }

      const data = await newPage(), python = await booted(data, `${origin(dataServer)}/`);
      assert.equal(await python("python -c 'import numpy, pandas, matplotlib.pyplot; " +
        "assert int(pandas.DataFrame({\"v\": numpy.arange(4)})[\"v\"].sum()) == 6'"), 0);
      await data.close();
      // A recipe without HTTP rows reaches nothing on the site dolly-build writes.
      assert.match((await dollyBuild(dataApp, "npx dolly-build Dollyfile-my-data my-data", name)).stdout, /no request: the recipe declares no HTTP row/);
      const mine = await newPage(), own = await booted(mine, `${origin(dataSite)}/`);
      assert.equal(await own("grep -qx 'MEAN 4.5' /home/dolly/mean.txt && python /home/dolly/mean.py | grep -qx 'MEAN 4.5'"), 0);
      assert.equal(await own("grep -qx DOLLY-SAMPLE /home/dolly/sample.txt && python -c 'import dolly_sample'"), 0);
      assert.equal(await own(`curl -fsS ${origin(declaredHost)}/declared/a > /dev/null`), 9, "a site whose recipe declares nothing");
      assert.ok(["/simple/dolly-sample/", "/project/dolly-sample/", "/files/dolly_sample-1.0-py3-none-any.whl"]
        .every(path => indexed.includes(path)), `the index served ${indexed}`);
      // Built again into a site of its own, through the proxy HTTP_PROXY names.
      proxied.length = 0;
      await promisify(execFile)("sh", ["-c", `npx dolly-build Dollyfile-my-data my-data-proxied --browser ${name === "chromium" ? "chrome" : name}`],
        { cwd: dataApp, env: { ...environment, HTTP_PROXY: origin(indexProxy) } });
      assert.ok(proxied.includes(`127.0.0.1:${index.address().port}`), `the build's proxy saw ${proxied}`);
      console.log(`npm packages: ${name} passed in ${((performance.now() - started) / 1000).toFixed(1)}s`);
    } finally { await browser.close(); }
  }
  // Nothing of it left the machine.
  assert.deepEqual(attempts, [], "requests beyond the machine");
  console.log(`npm packages: requests beyond the machine: none; the browsers' own, refused: ${[...vendors].sort().join(", ") || "none"}`);
} finally {
  for (const server of servers) server.close();
  for (const socket of [dns, sink, datagrams]) socket.close();
  await rm(work, { recursive: true, force: true });
}
