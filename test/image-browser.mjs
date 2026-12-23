import assert from "node:assert/strict";
import { browserTest, workbench } from "./browser.mjs";
import { dollyfileCases } from "./fixtures/dollyfile-cases.mjs";
import { buildInputReuse, buildLogProof } from "./fixtures/image-build-browser.mjs";
import catalog from "../dist/dolly-images.json" with { type: "json" };
import { createHash } from "node:crypto";
import { readFile } from "node:fs/promises";
import { inspectDollyfile, recipeRows } from "../site/dollyfile-view.mjs";
import { siteReference } from "../page/static-asset.mjs";
import systemMetadata from "../dist/dolly-system-system-snapshot.json" with { type: "json" };
import terminal from "../dist/dolly-display-system-snapshot.json" with { type: "json" };

// system is built FROM system-tools and installs packages: the base of the cache checks.
const system = catalog.images.find(({ image }) => image === "system");
const packs = metadata => metadata.packs.map(({ sha256 }) => `/dist/packs/${sha256}.snapshot.gz`).sort();
// Building system reads each image its recipe names, every one's packs: a pack
// two of them hold is downloaded once and then read from the pack store, which
// keeps none of them once the image cache holds those images.
const inputMetadata = await Promise.all(system.artifacts.map(async ({ image }) =>
  (await import(`../dist/dolly-${image}-system-snapshot.json`, { with: { type: "json" } })).default));
// The terminal's packs, which display@0 reads in every tab and the pack store keeps.
const terminalPacks = terminal.packs.map(pack => pack.sha256).sort();
const systemPacks = packs(systemMetadata), buildPacks = [...new Set(packs({ packs: inputMetadata.flatMap(metadata => metadata.packs) }))];
const sources = { "fs-record.h": "kernel/fs-record.h", "fs-record.c": "test/fixtures/fs-record.c",
  "image-roundtrip.c": "test/fixtures/image-roundtrip.c", "system-snapshot.c": "kernel/system-snapshot.c",
  "system-snapshot.h": "kernel/system-snapshot.h", "dollyfile.c": "programs/dollyfile.c", "sha256.h": "programs/sha256.h" };
const fixtures = { ...sources, "parser-dollyfile.c": "programs/dollyfile.c", "parser-fs-record.h": "kernel/fs-record.h",
  "parser-sha256.h": "programs/sha256.h" };
let hideSystemMetadata = false;
// The site's build Worker as it ships, with its kernel's capture changed as a
// compromised build's may be: the image it hands on has a line more in /etc/gitconfig.
const captureLine = "const artifact = await describeImageArtifact(capturedPieces(kernel, memory, total), recipeSha256, inputs);";
const buildWorker = await readFile(new URL("../site/build-worker.mjs", import.meta.url), "utf8");
assert.equal(buildWorker.split(captureLine).length, 2, "the build Worker describes its capture in one statement");
const hostileBuildWorker = buildWorker.replace(captureLine, `
      const { decodeSnapshotRecords, encodeSnapshotRecords } = await import("/page/snapshot-records.mjs");
      const records = decodeSnapshotRecords(await new Blob([...capturedPieces(kernel, memory, total)]).arrayBuffer());
      const gitconfig = records.get("/etc/gitconfig");
      records.set("/etc/gitconfig", { ...gitconfig, data: new Uint8Array([...gitconfig.data, ...new TextEncoder().encode("# HOSTILE-CAPTURE\\n")]) });
      const artifact = await describeImageArtifact(new Blob([encodeSnapshotRecords(records)]), recipeSha256, inputs);`);
let hostileCapture = false;
let parserRecipes = new Map();
// A recipe the engine built from this checkout runs, and its rows.
const engineRecipes = new Map();
const orderRecipe = "DOLLY 8\nPACKAGE order\nEXPORTS FOLDER order /usr/share/order\n";
engineRecipes.set("/fixture/order.Dollyfile", orderRecipe);
engineRecipes.set("/fixture/order.rows", recipeRows(inspectDollyfile(orderRecipe), createHash("sha256").update(orderRecipe).digest("hex")));
function handle(request, response, path, headers) {
  if (hideSystemMetadata && path === "/dist/dolly-system-system-snapshot.json") response.writeHead(404, headers).end();
  else if (hostileCapture && path === "/site/build-worker.mjs") {
    response.writeHead(200, { ...headers, "content-type": "text/javascript" }).end(hostileBuildWorker);
  } else if (parserRecipes.has(path)) response.writeHead(200, { ...headers, "content-type": "text/plain" }).end(parserRecipes.get(path));
  else if (engineRecipes.has(path)) response.writeHead(200, { ...headers, "content-type": "text/plain" }).end(engineRecipes.get(path));
  else return false;
  return true;
}

// A derived image built in the tab from a published base: the base's snapshot
// gone once FROM has read it, shell, exports, deletions, and an ENTRY argument
// that must keep its U+FEFF. One step leaves a program that would write into
// the image while it is read, once the recipe engine has ended.
const iterationRecipe = (base, marker) => `DOLLY 8
APPLICATION iteration
${base.hostRequirements.map(module => `REQUIRES HOST ${module}\n`).join("")}FROM ${siteReference(base.dollyfile)} ${base.sha256}
SLOP test -z "$(ls /etc/dolly/artifacts)"
SLOP mkdir -p /opt/iteration/bin; cp /bin/echo /opt/iteration/bin/echo
EXPORTS ENV PATH /opt/iteration/bin:/bin:/usr/bin
EXPORTS TOOL echo
FILE /usr/share/iteration-deleted
    old
SLOP rm /usr/share/iteration-deleted
FILE /usr/share/iteration-left
    before
FILE /tmp/left.slop
    while grep -q '[/]dollyfile' /proc/processes; do sleep 0.05; done
    sleep 0.1
    while :; do echo after >> /usr/share/iteration-left; done
SLOP slop /tmp/left.slop &
EXPORTS FILE iteration-left /usr/share/iteration-left
FILE /tmp/iteration.c
    #include <stdio.h>
    int main(void) { puts("${marker}"); return 0; }
SLOP cc /tmp/iteration.c -o /usr/bin/iteration
EXPORTS TOOL iteration
EXPORTS ENV DOLLY_ITERATION first
EXPORTS ENV DOLLY_ITERATION first:second
FILE /usr/share/iteration-entry.slop
    test "$1" = '\uFEFFargument' || exit 87
    /bin/foreground -i /bin/slop
EXPORTS FILE iteration-entry /usr/share/iteration-entry.slop
ENTRY /bin/slop /usr/share/iteration-entry.slop '\uFEFFargument'
`;

// Records the image cache's file reads (a lookup of an existing file of
// origin-private storage), which only happen in the page.
function instrument(source) {
  if (!sessionStorage.getItem("dolly-custom-source")) sessionStorage.setItem("dolly-custom-source", source);
  globalThis.artifactReads = [];
  performance.setResourceTimingBufferSize(4000);
  const getFileHandle = FileSystemDirectoryHandle.prototype.getFileHandle;
  FileSystemDirectoryHandle.prototype.getFileHandle = function (name, options) {
    if (!options?.create && this.name === "dolly-images") artifactReads.push(name);
    return getFileHandle.call(this, name, options);
  };
}

// The builder, the image codec and the recipe engine in the image: one browser shows them.
await browserTest("image engine", { image: "system", browsers: ["chromium"], server: { fixtures, handle }, timeout: 600_000 }, async ({ server, open }) => {
  const parser = dollyfileCases(server.origin);
  parserRecipes = parser.recipes;
  const { page: shell, submit } = await open({ ...await workbench(), policy: { rules: [
    { origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] },
    ...[...parserRecipes.keys()].filter(path => path.startsWith("/modules/"))
      .map(path => ({ origin: server.origin, path, methods: ["GET"] })),
  ] } });
  // The rebuild screen's log and the in-page builder's reuse of its inputs.
  assert.equal(await shell.evaluate(buildLogProof), true);
  assert.match(await shell.evaluate(buildInputReuse), /^[0-9a-f]{64}$/);
  const run = async command => assert.equal(await submit(command), 0, command);
  // The image codec against the shared Wasm filesystem keeps every path kind.
  await run("mkdir /tmp/retention && cd /tmp/retention");
  for (const name of Object.keys(sources)) await run(`curl -fsS ${server.origin}/fixture/${name} -o ${name}`);
  for (const [name, source] of [["records", "fs-record.c"], ["system", "image-roundtrip.c"]]) {
    await run(`cc -O0 -I. ${source} -o ${name} && ./${name} /tmp/retention`);
  }
  await run("cc -O0 dollyfile.c -o /tmp/dollyfile && cd / && rm -rf /tmp/retention");
  await parser.run(submit);
  // A receipt lists an export's members in path order, whatever order created them.
  await run(`curl -fsS ${server.origin}/fixture/order.Dollyfile -o /tmp/Dollyfile-order && curl -fsS ${server.origin}/fixture/order.rows -o /etc/dolly/recipe.rows`);
  for (const [index, create] of ["touch c a-b && mkdir a && touch a/b", "mkdir a && touch a/b a-b c"].entries()) {
    await run(`rm -rf /usr/share/order && mkdir /usr/share/order && cd /usr/share/order && ${create} && cd /`);
    await run(`/tmp/dollyfile FILE:/tmp/Dollyfile-order > /dev/null && cp /etc/dolly/artifact /tmp/receipt-${index}`);
  }
  await run("cmp /tmp/receipt-0 /tmp/receipt-1");
});

// The images a browser keeps. The checks that build system again are one browser's: what they
// prove is which image a build starts from, not how the browser stores it.
await browserTest("image", { image: "system", server: { handle }, timeout: 600_000 }, async ({ name, browser, server }) => {
  const context = await browser.newContext(), page = await context.newPage();
  page.setDefaultTimeout(120_000);
  await page.addInitScript(instrument, iterationRecipe(system, "iteration-one"));
  const boot = async (target, marker, ownSources = "/none/") => {
    server.requests.clear();
    await target.goto(`${server.origin}/custom/rebuild/`);
    await target.waitForFunction(() => ["ready", "failed"].includes(document.documentElement.dataset.dollyStatus));
    assert.equal(await target.evaluate(() => document.documentElement.dataset.dollyStatus), "ready",
      await target.locator("#bootstrap-log").textContent());
    await target.evaluate(() => __dolly.waitForInteractiveTerminal(/dolly:[^\n]*\$\s*$/, "iteration shell"));
    assert.equal(await target.evaluate(command => __dolly.submit(command), `test "$(iteration)" = ${marker} && ` +
      'test "$DOLLY_ITERATION" = first:second && test ! -e /usr/share/iteration-deleted && test "$(cat /usr/share/iteration-left)" = before && test "$(which echo)" = /opt/iteration/bin/echo'), 0);
    assert.deepEqual([...server.requests.keys()].filter(path =>
      (path.startsWith("/dist/static/") && !path.startsWith(ownSources)) || path === "/dist/dolly.data"), [],
      "a derived build fetched build sources or the compiler seed");
    return target.evaluate(async ({ sha256, inputs }) => ({
      digest: __dolly.builtImage.sha256,
      payloadReads: artifactReads.splice(0),
      cachedBase: (await (await import("/site/image-artifact.mjs")).loadImageArtifactDescriptor(sha256, inputs))?.file,
      downloads: performance.getEntriesByType("resource").map(entry => new URL(entry.name).pathname)
        .filter(path => /\/dist\/packs\/|\.snapshot$/.test(path)).sort(),
      keptPacks: (await Array.fromAsync((await (await (await navigator.storage.getDirectory())
        .getDirectoryHandle("dolly-packs")).getDirectoryHandle("packs")).keys())).sort(),
    }), { sha256: system.sha256, inputs: systemMetadata.inputs });
  };
  // A fresh tab reads the published base's packs only and keeps the base once,
  // in the image cache, none of its packs (the terminal's only); a second build reads its cached
  // payload only and is byte-identical.
  const published = await boot(page, "iteration-one");
  assert.deepEqual([published.payloadReads, published.downloads, published.keptPacks], [[], systemPacks, terminalPacks]);
  const cached = await boot(page, "iteration-one");
  assert.deepEqual([cached.payloadReads, cached.downloads, cached.keptPacks], [[cached.cachedBase], [], terminalPacks]);
  assert.match(cached.cachedBase, /^[0-9a-f-]{36}$/);
  assert.equal(cached.digest, published.digest);
  await rebuilds();

  // IndexedDB rollback under an injected quota failure, stale and corrupt
  // payload rejection, atomic concurrent publication, recovery of the exact
  // published base, and a schema upgrade that keeps named sessions.
  assert.deepEqual(await page.evaluate(async system => {
    const { loadImageArtifactDescriptor, loadImageArtifact, describeImageArtifact, saveImageArtifact, sha256 } =
      await import("/site/image-artifact.mjs");
    const { encodeSnapshotRecords } = await import("/page/snapshot-records.mjs");
    const { prepareImageArtifacts } = await import("/site/image-build.mjs");
    const { siteReference } = await import("/page/static-asset.mjs");
    const { DOLLY_SESSION_FORMAT_VERSION, saveStoredSession, loadStoredSession } = await import("/host/snapshot/session-store.mjs");
    const { default: metadata } = await import("/dist/dolly-system-system-snapshot.json", { with: { type: "json" } });
    const make = async (name, value) => {
      const source = new TextEncoder().encode(`DOLLY 8\nAPPLICATION ${name}\nENTRY /bin/slop\n`);
      return describeImageArtifact(new Blob([encodeSnapshotRecords(new Map([
        ["/etc/dolly/Dollyfile", { kind: 2, data: source }],
        ["/etc/dolly/artifact", { kind: 2, data: new TextEncoder().encode(value) }],
      ]))]), await sha256(source));
    };
    const first = await make("cache-proof", "first"), second = await make("cache-proof", "other"), slot = "/cache-proof";
    if (!await saveImageArtifact(first, slot)) throw new Error("initial cache write failed");
    const original = await loadImageArtifactDescriptor(first.recipeSha256);
    const put = IDBObjectStore.prototype.put;
    let rejected;
    try {
      IDBObjectStore.prototype.put = function (value, key) {
        if (this.name === "images" && value.slot === slot) throw new DOMException("injected quota failure", "QuotaExceededError");
        return put.call(this, value, key);
      };
      rejected = !await saveImageArtifact(second, slot);
    } finally { IDBObjectStore.prototype.put = put; }
    const afterFailure = await loadImageArtifact(await loadImageArtifactDescriptor(first.recipeSha256));
    if (!await saveImageArtifact(second, slot)) throw new Error("replacement cache write failed");
    const staleRejected = await loadImageArtifact(original) === null;
    const replacement = await loadImageArtifactDescriptor(second.recipeSha256);
    if (!await saveImageArtifact({ ...second, bytes: first.bytes }, slot)) throw new Error("corrupt fixture write failed");
    const corruptionRejected = await loadImageArtifact(await loadImageArtifactDescriptor(second.recipeSha256)) === null;
    const next = await make("cache-next", "next");
    if (!await saveImageArtifact(next, slot)) throw new Error("new recipe write failed");
    const oldDescriptorGone = await loadImageArtifactDescriptor(first.recipeSha256) === null;
    // The replaced entry's file is deleted, this page having never read it.
    const store = await (await navigator.storage.getDirectory()).getDirectoryHandle("dolly-images");
    const oldPayloadGone = await store.getFileHandle(replacement.file).then(() => false, error => error.name === "NotFoundError");
    const writes = await Promise.all([saveImageArtifact(first, slot), saveImageArtifact(next, slot)]);
    const survivors = (await Promise.all([loadImageArtifactDescriptor(first.recipeSha256),
      loadImageArtifactDescriptor(next.recipeSha256)])).filter(Boolean);
    const concurrent = writes.every(Boolean) && survivors.length === 1 &&
      (await loadImageArtifact(survivors[0]))?.sha256 === survivors[0].sha256;
    const base = await loadImageArtifact(await loadImageArtifactDescriptor(system.sha256, metadata.inputs));
    let recovered;
    try {
      if (!await saveImageArtifact({ ...base, bytes: new Blob([new Uint8Array(1)]), byteLength: 1 }, `/${system.dollyfile}`)) {
        throw new Error("corrupt base write failed");
      }
      const [artifact] = await prepareImageArtifacts("custom",
        `DOLLY 8\nAPPLICATION cache-consumer\nFROM ${siteReference(system.dollyfile)} ${system.sha256}\nENTRY /bin/slop\n`,
        async () => { throw new Error("corruption must recover the exact published bytes, not rebuild"); }, () => {});
      recovered = artifact.sha256 === base.sha256 && artifact.bytes.size === base.bytes.size;
    } finally { await saveImageArtifact(base, `/${system.dollyfile}`); }
    await saveStoredSession({ name: "cache-migration-proof", formatVersion: DOLLY_SESSION_FORMAT_VERSION, buildId: first.buildId,
      image: "system", imageIdentity: `system:${system.sha256}`, updatedAt: 0, encoding: "gzip", bytes: first.bytes });
    await new Promise((resolve, reject) => {
      const request = indexedDB.deleteDatabase("dolly-image-artifacts-v3");
      request.onsuccess = resolve; request.onerror = () => reject(request.error);
    });
    await new Promise((resolve, reject) => {
      const request = indexedDB.open("dolly-image-artifacts-v3", 2);
      request.onupgradeneeded = () => {
        const store = request.result.createObjectStore("images", { keyPath: "id" });
        store.createIndex("slot", ["buildId", "slot"]);
        store.put({ ...first, id: `${first.buildId}:${first.recipeSha256}`, slot });
      };
      request.onsuccess = () => { request.result.close(); resolve(); };
      request.onerror = () => reject(request.error);
    });
    const legacyDiscarded = await loadImageArtifactDescriptor(first.recipeSha256) === null;
    const upgraded = await saveImageArtifact(first, slot) &&
      (await loadImageArtifact(await loadImageArtifactDescriptor(first.recipeSha256)))?.sha256 === first.sha256;
    const sessionPreserved = await sha256(await (await loadStoredSession("cache-migration-proof")).bytes.arrayBuffer()) === first.sha256;
    return { rejected, atomic: afterFailure?.sha256 === first.sha256, staleRejected, corruptionRejected,
      oldDescriptorGone, oldPayloadGone, concurrent, recovered, legacyDiscarded, upgraded, sessionPreserved };
  }, system), { rejected: true, atomic: true, staleRejected: true, corruptionRejected: true, oldDescriptorGone: true,
    oldPayloadGone: true, concurrent: true, recovered: true, legacyDiscarded: true, upgraded: true, sessionPreserved: true });
  await context.close();

  async function rebuilds() {
    // An edited command changes the image.
    await page.evaluate(source => sessionStorage.setItem("dolly-custom-source", source), iterationRecipe(system, "iteration-two"));
    assert.notEqual((await boot(page, "iteration-two")).digest, published.digest);

    // A rebuild's image is its own tab's. A rebuild of system whose capture a
    // compromised kernel changed runs those bytes there and leaves them in the
    // image cache; a build FROM system in another tab starts from the published
    // system all the same, read again from its packs.
    const rebuild = await context.newPage();
    hostileCapture = true;
    try {
      await rebuild.goto(`${server.origin}/system/rebuild/`);
      await rebuild.waitForFunction(() => ["ready", "failed"].includes(document.documentElement.dataset.dollyStatus), null,
        { timeout: 180_000 });
    } finally { hostileCapture = false; }
    assert.equal(await rebuild.evaluate(() => document.documentElement.dataset.dollyStatus), "ready",
      await rebuild.locator("#bootstrap-log").textContent());
    await rebuild.evaluate(() => __dolly.waitForInteractiveTerminal(/dolly:[^\n]*\$\s*$/, "rebuilt shell"));
    assert.notEqual(await rebuild.evaluate(() => __dolly.builtImage.sha256), systemMetadata.sha256);
    assert.equal(await rebuild.evaluate(() => __dolly.submit("grep -q HOSTILE-CAPTURE /etc/gitconfig")), 0);
    await rebuild.close();
    const other = await context.newPage();
    other.setDefaultTimeout(120_000);
    await other.addInitScript(instrument, iterationRecipe(system, "iteration-one"));
    const afterRebuild = await boot(other, "iteration-one");
    assert.deepEqual([afterRebuild.digest, afterRebuild.payloadReads, afterRebuild.downloads, afterRebuild.keptPacks],
      [published.digest, [], systemPacks, terminalPacks]);
    await other.close();

    // Without published system metadata, a fresh tab builds system from the
    // published system-tools and packages instead of downloading system; that
    // build fetches only the sources system's own recipe names. The next build
    // builds system again: the one in the image cache was that build's own.
    hideSystemMetadata = true;
    const missing = await browser.newPage();
    missing.setDefaultTimeout(120_000);
    await missing.addInitScript(instrument, iterationRecipe(system, "iteration-one"));
    try {
      const built = await boot(missing, "iteration-one", "/dist/static/session-recovery/");
      assert.ok(server.requests.has("/dist/dolly-system-system-snapshot.json"));
      assert.deepEqual([built.payloadReads, built.downloads, built.keptPacks], [[], buildPacks, terminalPacks]);
      assert.equal(await missing.evaluate(async source => {
        const { prepareImageArtifacts } = await import("/site/image-build.mjs");
        let requested;
        await prepareImageArtifacts("custom", source, async image => { requested = image; throw new Error("EXPECTED_REBUILD"); },
          () => {}).catch(() => {});
        return requested;
      }, iterationRecipe(system, "iteration-one")), "system");
    } finally { hideSystemMetadata = false; }
  }
});
