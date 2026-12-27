import assert from "node:assert/strict";
import { randomBytes } from "node:crypto";
import { sha256 as pin } from "../scripts/sha256.mjs";
import { cp, mkdtemp, mkdir, readFile, readdir, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { dirname, resolve } from "node:path";
import { brotliCompressSync, brotliDecompressSync } from "node:zlib";
import test from "node:test";
import { exportCloudflarePages, pagesAsset, pagesHeaders, refuseChange, versionHeaders } from "../scripts/export-cloudflare-pages.mjs";
import { checkDeployment, checkLimit, mirrorVersion } from "../scripts/published-version.mjs";
import { fileManifest } from "../scripts/site-release.mjs";
import { decodeStaticAsset } from "../page/static-asset.mjs";
import { startPagesHost } from "./pages-host.mjs";

test("Pages transport compresses source assets and splits incompressible files without changing decoded bytes", async () => {
  const small = Buffer.from("ordinary asset");
  assert.equal((await pagesAsset(small, "small.wasm")).bytes, small);
  assert.equal((await pagesAsset(small, "pack.snapshot.gz")).compressed, false);
  const large = Buffer.alloc(25 * 1024 * 1024 + 1, 65);
  const encoded = await pagesAsset(large, "dist/dolly.data");
  assert.equal(encoded.compressed, true);
  assert.ok(encoded.bytes.length < 25 * 1024 * 1024);
  assert.deepEqual(brotliDecompressSync(encoded.bytes), large);
  for (const [bytes, path] of [[large, `dist/packs/${"a".repeat(64)}.snapshot.gz`],
    [randomBytes(large.length), "dist/static/incompressible.data"],
    [randomBytes(large.length), "dist/dolly.data"]]) {
    const asset = await pagesAsset(bytes, path);
    assert.equal(asset.compressed, false);
    assert.deepEqual(Buffer.concat(asset.parts), bytes);
    assert.ok(asset.parts.every(part => part.length <= 20 * 1024 * 1024));
    assert.equal(JSON.parse(asset.bytes).byteLength, bytes.length);
  }
  await assert.rejects(pagesAsset(large, "dist/dolly.wasm"), /new delivery check/);
  await assert.rejects(pagesAsset(Buffer.from('{"byteLength":1}'), "dist/static/a.json"), /parts manifest/);
});

const pack = `dist/packs/${"c".repeat(64)}.snapshot.gz`;

// A published version as the exporter leaves it: its files, the headers its
// transformed files need, and the list of both.
async function publish(archive, name, files, headers = "") {
  const all = { "404.html": `${name} has no such page`, "deployment.headers": headers,
    "llms.txt": `# Dolly ${name}\n\n> Runs in a tab.\n\n- [Menu](./): every image\n- [System](Dollyfile-system): a recipe\n- [Source](https://example.org/dolly)\n`,
    ...files };
  for (const [path, contents] of Object.entries(all)) {
    await mkdir(dirname(resolve(archive, name, path)), { recursive: true });
    await writeFile(resolve(archive, name, path), contents);
  }
  await writeFile(resolve(archive, name, "deployment.sha256"), await fileManifest(resolve(archive, name), Object.keys(all)));
}

test("a published version's later deployment adds its showcase, or to it, and the link to it, and changes nothing else", () => {
  const list = files => Object.entries(files).map(([path, digit]) => `${digit.repeat(64)}  ${path}\n`).sort().join("");
  const core = { "index.html": "1", "default/index.html": "2", "deployment.headers": "3", "release/files.sha256": "4" };
  const showcase = { ...core, "index.html": "5", "release/files.sha256": "6", "agents/index.html": "7", "agents/videos/a.mp4": "8" };
  refuseChange("v0.1.0", list(core), list(showcase));
  assert.throws(() => refuseChange("v0.1.0", list(core), list({ ...showcase, "default/index.html": "9" })), /changed default\/index\.html/);
  assert.throws(() => refuseChange("v0.1.0", list(core), list({ ...showcase, "deployment.headers": "9" })), /changed deployment\.headers/);
  assert.throws(() => refuseChange("v0.1.0", list(core), list({ ...showcase, "page/extra.mjs": "9" })), /added page\/extra\.mjs/);
  assert.throws(() => refuseChange("v0.1.0", list(core), list(core)), /adds none/);
  // Demo videos are added to a published showcase (the owner, 10 December 2026).
  refuseChange("v0.1.0", list(showcase), list({ ...showcase, "agents/index.html": "9", "agents/videos/b.mp4": "9" }));
  assert.throws(() => refuseChange("v0.1.0", list(showcase), list({ ...showcase, "default/index.html": "9" })), /changed default\/index\.html/);
});

test("a version's header rules name only its own compressed files", () => {
  assert.equal(versionHeaders(["dist/dolly.data", "dist/static/default/zig.wasm"]).split("\n\n").length, 2);
  assert.equal(versionHeaders([]), "");
  assert.throws(() => versionHeaders(["dist/static/a\n/*"]), /invalid Pages header path/);
  assert.throws(() => versionHeaders(["page/browser.mjs"]), /invalid Pages header path/);
  const version = { name: "v0.1.0", paths: [] };
  for (const forged of ["/*\n  Access-Control-Allow-Origin: any\n", "/:any/file\n  X-Dolly-Parts: 1\n", "/file\n"]) {
    assert.throws(() => pagesHeaders([{ ...version, headers: forged }]), /invalid deployment.headers/);
  }
  assert.throws(() => pagesHeaders([{ name: "v0.1.0", paths: [], headers: versionHeaders(
    Array.from({ length: 95 }, (_, index) => `dist/static/file-${index}`)) }]), /100 header rules exceeded: v0\.1\.0 need 101/);
});

test("the Content-Security-Policy covers the versions whose pages hold no inline script, and the root's pages", () => {
  const rules = pagesHeaders(["v0.1.5", "v0.1.6", "v0.1.7"].map(name => ({ name, paths: [], headers: "" }))).split("\n\n");
  const policed = rules.filter(rule => rule.includes("Content-Security-Policy")).map(rule => rule.slice(0, rule.indexOf("\n")));
  assert.deepEqual(policed, ["/", "/404.html", "/v0.1.6/*", "/v0.1.7/*"]);
  assert.ok(rules.find(rule => rule.startsWith("/*\n")).includes("Cross-Origin-Embedder-Policy: require-corp"));
  assert.ok(!pagesHeaders([{ name: "v0.1.5", paths: [], headers: "" }]).includes("Content-Security-Policy"));
});

test("one deployment serves every published version under its path and nothing else", async t => {
  const root = await mkdtemp(resolve(tmpdir(), "dolly-pages-test-"));
  t.after(() => rm(root, { recursive: true, force: true }));
  const archive = resolve(root, "published"), output = resolve(root, "deployment");
  const page = "<!doctype html><title>Dolly</title>", data = brotliCompressSync(Buffer.from("seed ".repeat(64)));
  const recipe = version => `DOLLY 6\nPACKAGE system\n# ${version}\n`, source = version => `int main(void) { return ${version.length}; }\n`;
  // 0.1.0 stores its seed compressed; 0.10.0, the newest, stores it in parts
  // and its source archive compressed, as 0.1.0 stores the same archive. Both
  // store one pack in parts.
  const seed = [Buffer.from("seed "), Buffer.from("bytes")], whole = Buffer.concat(seed);
  const manifest = JSON.stringify({ byteLength: whole.length, sha256: pin(whole), parts: seed.map(part => ({ byteLength: part.length, sha256: pin(part) })) });
  await publish(archive, "v0.1.0", { "index.html": page, "default/index.html": page, "Dollyfile-system": recipe("v0.1.0"),
    "dist/static/system/main.c": source("v0.1.0"), "dist/dolly.data": data, "dist/static/default/zig.tar": data,
    [pack]: "{}", [`${pack}.part-0`]: "pack" }, versionHeaders(["dist/dolly.data", "dist/static/default/zig.tar"]));
  await publish(archive, "v0.10.0", { "index.html": page, "default/index.html": page, "Dollyfile-system": recipe("v0.10.0"),
    "dist/static/system/main.c": source("v0.10.0"), "dist/dolly.data": manifest, "dist/dolly.data.part-0": seed[0], "dist/dolly.data.part-1": seed[1],
    "dist/static/default/zig.tar": data, [pack]: "{}", [`${pack}.part-0`]: "pack", "page/browser.mjs": "export {};\n" },
    versionHeaders(["dist/static/default/zig.tar"]));
  await publish(archive, "v0.2.0", { "index.html": page, "gone/index.html": page, "Dollyfile-system": recipe("v0.2.0"),
    "dist/static/system/main.c": source("v0.2.0"), "dist/dolly.data": "small seed" });
  const summary = await exportCloudflarePages(archive, output);
  assert.deepEqual([summary.newest, Object.keys(summary.versions)], ["v0.10.0", ["v0.1.0", "v0.2.0", "v0.10.0"]]);
  assert.equal(summary.files, (await readdir(output, { recursive: true, withFileTypes: true })).filter(entry => entry.isFile()).length);
  assert.deepEqual((await readdir(output)).sort(), ["404.html", "_headers", "_redirects", "robots.txt", "v0.1.0", "v0.10.0", "v0.2.0"]);

  const host = await startPagesHost(output);
  t.after(() => host.close());
  const get = path => fetch(host.origin + path, { redirect: "manual", headers: { "accept-encoding": "identity" } });
  const root302 = await get("/");
  assert.deepEqual([root302.status, root302.headers.get("location")], [302, "/v0.10.0/"]);
  // A page the newest version has is found without a version too.
  assert.equal((await get("/default/")).headers.get("location"), "/v0.10.0/default/");
  // One that only an older version has leads to the front page.
  assert.equal((await get("/gone/")).headers.get("location"), "/v0.10.0/");
  assert.equal((await get("/v0.2.0/gone/")).status, 200);
  for (const path of ["/index.html", "/desktop/", "/Dollyfile-system", "/dist/static/system/main.c", "/deployment.sha256", "/_headers", "/dist/packs/"]) {
    assert.equal((await get(path)).status, 404, path);
  }
  assert.equal(await (await get("/nowhere/")).text(), "v0.10.0 has no such page");

  // robots.txt exists once, at the root, and speaks for the newest version:
  // its text is that version's llms.txt, every path it names is served, and
  // /llms.txt leads to the same version's own file.
  const robots = await (await get("/robots.txt")).text();
  assert.ok(robots.includes("Dolly v0.10.0") && !robots.includes("Dolly v0.1.0\n") && !robots.includes("Dolly v0.2.0"));
  assert.ok(robots.includes("https://example.org/dolly"));
  const named = [...robots.matchAll(/^#.* (\/v\d+\.\d+\.\d+\/[^\s:]*)/gm)].map(([, path]) => path);
  assert.deepEqual(named, ["/v0.10.0/", "/v0.10.0/Dollyfile-system"]);
  for (const path of named) assert.equal((await get(path)).status, 200, path);
  const about = await get("/llms.txt");
  assert.deepEqual([about.status, about.headers.get("location")], [302, "/v0.10.0/llms.txt"]);
  assert.match(await (await get("/v0.10.0/llms.txt")).text(), /^# Dolly v0\.10\.0\n/);
  // Its rules keep a crawler out of each version's bulk and off no page or other file.
  const rules = [...robots.matchAll(/^Disallow: (\S+)$/gm)].map(([, rule]) => rule);
  for (const [version, count] of Object.entries(summary.versions)) {
    const files = (await readdir(resolve(output, version), { recursive: true, withFileTypes: true })).filter(entry => entry.isFile())
      .map(entry => `/${version}/${resolve(entry.parentPath, entry.name).slice(resolve(output, version).length + 1)}`);
    assert.equal(files.length, count);
    for (const file of files) {
      const url = file.replace(/index\.html$/, "");
      assert.equal(rules.some(rule => url.startsWith(rule)), file.startsWith(`/${version}/dist/`), url);
    }
  }

  // A reference a recipe writes is a file of that version: the
  // recipe and the source it pins come back as that version's bytes.
  for (const version of ["v0.1.0", "v0.2.0", "v0.10.0"]) {
    for (const [path, bytes] of [["Dollyfile-system", recipe(version)], ["dist/static/system/main.c", source(version)]]) {
      const response = await get(`/${version}/${path}`);
      assert.deepEqual([response.status, pin(Buffer.from(await response.arrayBuffer()))], [200, pin(bytes)], `/${version}/${path}`);
    }
  }

  // Every response is isolated. A version's files are immutable; its pages,
  // and what it does not have, are not cached.
  const header = async (path, name) => (await get(path)).headers.get(name);
  const immutable = "public, max-age=31536000, immutable, no-transform";
  for (const path of ["/v0.1.0/", "/v0.1.0/default/", "/v0.10.0/", "/v0.10.0/default/", "/robots.txt"]) {
    assert.equal(await header(path, "cross-origin-embedder-policy"), "require-corp", path);
    assert.equal(await header(path, "cache-control"), "no-store", path);
  }
  for (const path of ["/v0.1.0/Dollyfile-system", "/v0.1.0/dist/static/system/main.c", `/v0.1.0/${pack}`, "/v0.10.0/page/browser.mjs", "/v0.10.0/deployment.sha256"]) {
    assert.equal(await header(path, "cross-origin-resource-policy"), "same-origin", path);
    assert.equal(await header(path, "cache-control"), immutable, path);
  }
  const missing = await get("/v0.1.0/src/missing.mjs");
  assert.deepEqual([missing.status, missing.headers.get("cache-control"), await missing.text()], [404, "no-store", "v0.1.0 has no such page"]);
  assert.equal(await header("/v0.1.0/Dollyfile-system", "content-type"), "text/plain; charset=utf-8");
  // The same file stored differently by two versions is served as each stored it.
  for (const [version, encoding] of [["v0.1.0", "br"], ["v0.10.0", null], ["v0.2.0", null]]) {
    assert.equal(await header(`/${version}/dist/dolly.data`, "content-encoding"), encoding, version);
  }
  // A page knows a manifest by its content.
  const url = `${host.origin}/v0.10.0/dist/dolly.data`;
  assert.deepEqual(Buffer.from(await (await decodeStaticAsset(await fetch(url), url, {}, whole.length)).arrayBuffer()), whole);
  // Stored the same way by every version that has it: one rule for all of them.
  // A file in parts needs none.
  for (const version of ["v0.1.0", "v0.10.0"]) {
    assert.equal(await header(`/${version}/dist/static/default/zig.tar`, "content-encoding"), "br");
  }
  const headers = await readFile(resolve(output, "_headers"), "utf8");
  assert.deepEqual([headers.split("zig.tar").length, headers.split(pack).length], [2, 1]);

  // The live site is the second copy: a mirror takes a version back, file by
  // file against its list, and finds a byte changed after a deploy.
  const mirror = resolve(root, "mirror");
  await mkdir(mirror);
  await mirrorVersion(host.origin, "v0.1.0", mirror);
  for (const path of ["deployment.sha256", "index.html", "default/index.html", "dist/dolly.data", `${pack}.part-0`]) {
    assert.deepEqual(await readFile(resolve(mirror, "v0.1.0", path)), await readFile(resolve(archive, "v0.1.0", path)), path);
  }
  assert.deepEqual(await exportCloudflarePages(mirror, resolve(root, "redeployed")).then(({ versions }) => versions), { "v0.1.0": summary.versions["v0.1.0"] });
  await assert.rejects(mirrorVersion(host.origin, "v0.1.0", mirror), /already exists/);
  // The archive and the deployment share their files, so the byte changes in both.
  await writeFile(resolve(output, "v0.10.0/page/browser.mjs"), "export {};;");
  await assert.rejects(mirrorVersion(host.origin, "v0.10.0", mirror), /page\/browser\.mjs differs/);
  assert.deepEqual(await readdir(mirror), ["v0.1.0"]);
  await assert.rejects(exportCloudflarePages(archive, resolve(root, "tampered")), /published v0\.10\.0 differs from its deployment\.sha256/);
});

test("the check of a deployed site finds what is wrong by a sample, and never fetches a large file", async t => {
  const root = await mkdtemp(resolve(tmpdir(), "dolly-pages-check-"));
  t.after(() => rm(root, { recursive: true, force: true }));
  const archive = resolve(root, "published"), output = resolve(root, "deployment");
  const page = "<!doctype html><title>Dolly</title>", large = "dist/static/default/large.data";
  await publish(archive, "v0.1.9", { "index.html": page, "Dollyfile-system": "DOLLY 6\n" });
  await publish(archive, "v0.1.10", { "index.html": page, "default/index.html": page, "404.html": "none", "Dollyfile-system": "DOLLY 6\n",
    "page/browser.mjs": "export {};\n", "agents/index.html": page, [large]: "x".repeat(2 * checkLimit),
    ...Object.fromEntries(Array.from({ length: 200 }, (_, index) => [`docs/${index}.txt`, `text ${index}\n`])) });
  await exportCloudflarePages(archive, output);
  // What the site serves is a copy of its own, for the deployment to be compared with.
  const live = resolve(root, "live");
  await cp(output, live, { recursive: true });
  const host = await startPagesHost(live);
  t.after(() => host.close());
  const check = limit => checkDeployment(host.origin, output, "v0.1.10", limit);

  const { versions, received, sizes, sampled } = await check();
  assert.deepEqual(versions, ["v0.1.9", "v0.1.10"]);
  assert.ok(sampled >= 40 && sizes > 0 && received < 100_000, `${sampled} files, ${sizes} sizes, ${received} bytes`);
  await assert.rejects(check(1000), /would receive more than 1000 bytes/);

  const spoiled = async (path, contents, failure) => {
    const file = resolve(live, path), kept = await readFile(file);
    await writeFile(file, contents);
    await assert.rejects(check(), failure, path);
    await writeFile(file, kept);
  };
  const other = Buffer.from(await readFile(resolve(output, "v0.1.9/deployment.sha256")));
  other[0] ^= 1;
  await spoiled("v0.1.9/deployment.sha256", other, /v0\.1\.9\/deployment\.sha256 .*differs/);
  await spoiled("v0.1.10/page/browser.mjs", "export [];\n", /page\/browser\.mjs .*differs/);
  await spoiled("v0.1.10/page/browser.mjs", "export {};\n".repeat(9), /serves more than the 11 bytes/);
  await spoiled(`v0.1.10/${large}`, "cut off", /large\.data is HTTP 200 with 7 bytes/);
  await spoiled("robots.txt", "User-agent: *\n", /another robots\.txt/);
  await check();
});

test("Pages export refuses what it cannot publish whole and leaves nothing behind", async t => {
  const root = await mkdtemp(resolve(tmpdir(), "dolly-pages-test-"));
  t.after(() => rm(root, { recursive: true, force: true }));
  const archive = resolve(root, "published");
  await publish(archive, "v0.1.0", {});
  await assert.rejects(exportCloudflarePages(archive, root), /destination already exists/);
  await assert.rejects(exportCloudflarePages(archive, resolve(archive, "output")), /cannot modify its sources/);
  await assert.rejects(exportCloudflarePages(resolve(root, "missing"), resolve(root, "output")), /ENOENT/);
  // A release is exported from its seal, a published version's later one too.
  await mkdir(resolve(root, "release/page"), { recursive: true });
  for (const version of ["0.1.0", "0.2.0"]) {
    await writeFile(resolve(root, "release/page/version.mjs"), `export const DOLLY_VERSION = "${version}";\n`);
    await assert.rejects(exportCloudflarePages(archive, resolve(root, "output"), resolve(root, "release")), /ENOENT/);
  }
  await writeFile(resolve(archive, "notes.txt"), "not a version");
  await assert.rejects(exportCloudflarePages(archive, resolve(root, "output")), /not a version: notes\.txt/);
  await rm(resolve(archive, "notes.txt"));
  // Pages takes 20,000 files: the versions are named and none is dropped.
  const files = count => Object.fromEntries(Array.from({ length: count - 4 }, (_, index) => [`files/${index}`, ""]));
  await publish(archive, "v0.2.0", files(10000));
  await publish(archive, "v0.3.0", files(9993));
  await assert.rejects(exportCloudflarePages(archive, resolve(root, "output")),
    /20,000-file limit exceeded by 1: v0\.1\.0 has 4 files, v0\.2\.0 has 10000 files, v0\.3\.0 has 9993 files/);
  assert.deepEqual((await readdir(root)).sort(), ["published", "release"]);
});
