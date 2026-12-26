import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtemp, mkdir, readdir, readFile, readlink, rename, rm, symlink, writeFile } from "node:fs/promises";
import { once } from "node:events";
import { tmpdir } from "node:os";
import { resolve } from "node:path";
import test from "node:test";
import { fileManifest, publishRelease, siteManifest, sourceManifest, verifyPageRecords, verifyRelease } from "../scripts/site-release.mjs";
import { recordsAttribute, routeRecords } from "../scripts/image-menu.mjs";
import { rootPaths } from "../scripts/release-layout.mjs";
import { createReleaseServer } from "../scripts/serve.mjs";
import { sha256 } from "../scripts/sha256.mjs";
import { pathToFileURL } from "node:url";
import { documentsPage, frontPage, imagesPage, needsWebgpu, ownPages, packageDomain, webgpuDemos } from "../scripts/package-domain.mjs";
import { DOLLY_VERSION } from "../page/version.mjs";

test("a demo's own page stands at its image's address, and names nothing from the server's root", async t => {
  const root = await mkdtemp(resolve(tmpdir(), "dolly-own-page-test-"));
  t.after(() => rm(root, { recursive: true, force: true }));
  for (const folder of ["site/bell", "site/plain", "demos/bell/public"]) await mkdir(resolve(root, folder), { recursive: true });
  const catalog = new Map(["bell", "plain"].map(image => [image, { image, hostRequirements: [], sha256: image }]));
  const registry = JSON.stringify({ images: [...catalog.values()] });
  const ordinary = image => `<main id="terminal"${recordsAttribute(routeRecords(catalog.get(image), catalog))}></main>`;
  for (const image of ["bell", "plain"]) await writeFile(resolve(root, `site/${image}/index.html`), ordinary(image));
  const page = resolve(root, "demos/bell/public/index.html"), demos = pathToFileURL(`${root}/demos/`);
  await writeFile(page, '<main id="dolly"></main><script type="module" src="./main.mjs"></script>');
  await writeFile(resolve(root, "demos/bell/public/main.mjs"), 'import { boot } from "../page/browser.mjs";');
  await ownPages(resolve(root, "site"), ["bell", "plain"], demos);
  assert.match(await readFile(resolve(root, "site/bell/index.html"), "utf8"), /main\.mjs/);
  assert.match(await readFile(resolve(root, "site/bell/main.mjs"), "utf8"), /boot/);
  assert.equal(await readFile(resolve(root, "site/plain/index.html"), "utf8"), ordinary("plain"));
  await verifyPageRecords(resolve(root, "site"), registry);
  await assert.rejects(verifyPageRecords(resolve(root, "site"), registry.replace('"sha256":"bell"', '"sha256":"newer"')), /bell: release page record mismatch/);
  await writeFile(page, "<main></main>");
  await assert.rejects(ownPages(resolve(root, "site"), ["bell"], demos), /image's records/);
  await writeFile(page, '<link rel="icon" href="/site/icon.svg">');
  await assert.rejects(ownPages(resolve(root, "site"), ["bell"], demos), /server's root/);
});

test("a demo that needs WebGPU has nothing of its own on the page before there is an adapter", async () => {
  const front = await readFile(new URL("../sites/slopshare.dev/index.html", import.meta.url), "utf8"), demos = webgpuDemos(front);
  assert.equal(demos.length, front.match(/ data-needs-webgpu/g).length);
  for (const { picture } of demos) await readFile(new URL(`../sites/slopshare.dev/${picture}`, import.meta.url));
  const main = `<main id="dolly" data-image-records="[{&quot;image&quot;:&quot;hill&quot;}]"></main>`;
  const page = needsWebgpu(`<!doctype html>
<html lang="en"><meta charset="utf-8"><title>A hill</title><link rel="icon" href="../site/icon.svg"><link rel="stylesheet" href="./page.css">
${main}<img src="./hill.jpg"><script type="module" src="./main.mjs"></script></html>`, "front/hill.webp");
  const [demo] = /<template id="demo">.*?<\/template>/s.exec(page), outside = page.replace(demo, "");
  for (const own of [main, "./page.css", "./hill.jpg", "./main.mjs"]) assert.ok(demo.includes(own) && !outside.includes(own), own);
  assert.ok(!/<script[^>]* src=/.test(demo), "Firefox reads ahead in a template");
  assert.match(outside, /<title>A hill<\/title>[\s\S]*src="\.\.\/front\/hill\.webp"[\s\S]*href="\.\.\/"/);
});

test("the front page has a card for each image of the release, and names those it leaves out", async () => {
  const source = await readFile(new URL("../sites/slopshare.dev/index.html", import.meta.url), "utf8");
  const made = images => { const lines = [], page = frontPage(source, images, line => lines.push(line)); return { page, lines }; };
  const cards = page => [...page.matchAll(/<a [^>]*href="\.\/([^"]+)"[^>]* data-window/g)].map(([, address]) => address);
  const named = address => address.replace("program/#", "").replace("cher/#", "").replace("/", "");
  const every = cards(source), all = [...new Set([...every.map(named), "cher"])];
  const whole = made(all);
  assert.deepEqual([cards(whole.page), whole.lines], [every.map(address => address.replace("program/", "cher/")), []]);

  const { page, lines } = made(["rise", "default", "cher", "python", "wine"]);
  assert.deepEqual(cards(page), ["default/", "cher/", "rise/", "cher/#python", "wine/"]);
  assert.deepEqual(lines, every.map(named).filter(image => !["rise", "default", "cher", "python", "wine"].includes(image))
    .map(image => `front page: no card for ${image}, its image is not in this release`));
  assert.deepEqual([...page.matchAll(/<h2[^>]*>([^<]*)/g)].map(([, heading]) => heading), ["Start", "Demos", "Programming", "Whole systems"]);
  assert.match(page, /href="#demos"/);

  const bare = made(["default", "python"]);
  assert.deepEqual(cards(bare.page), ["default/"]);
  assert.ok(bare.lines.includes("front page: no card for python, the image cher is not in this release"));
  assert.deepEqual([...bare.page.matchAll(/href="#([a-z]+)"/g)].map(([, id]) => id), ["start"]);
  assert.ok(!/id="(?:demos|programs)"/.test(bare.page));
  assert.ok(bare.page.includes("<footer>"));
});

test("domain packaging adds the showcase, with public navigation and pinned media", async t => {
  const root = await mkdtemp(resolve(tmpdir(), "dolly-domain-test-"));
  t.after(() => rm(root, { recursive: true, force: true }));
  await mkdir(resolve(root, "domain"));
  await writeFile(resolve(root, "domain/index.html"), await readFile(new URL("../menu.html", import.meta.url), "utf8"));
  const lost = await packageDomain(resolve(root, "domain"));
  assert.match(lost[0], /^front page: no card for \S+, /, "packaging is told of the cards it lost, and stops");
  // The front page leads to the site's other pages; every relative link of it is without a version of its own.
  const front = await readFile(resolve(root, "domain/index.html"), "utf8");
  for (const path of ["agents", "images", "licences", "changelog", "docs"]) assert.match(front, new RegExp(`href="\\./${path}/"`), path);
  assert.ok(!/href="\/|https?:\/\/slopshare|"\.\/program\//.test(front));
  const page = await readFile(resolve(root, "domain/agents/index.html"), "utf8");
  // Its look is the front page's own.
  assert.ok(page.includes(/<style>[\s\S]*?<\/style>/.exec(front)[0].replaceAll('"./', '"../')));
  // Its links are relative, so they lead to this site's pages wherever it is mounted.
  const links = [...page.matchAll(/<a href="([^"]+)"/g)].map(([, link]) => new URL(link, "https://site.example/v0.1.0/agents/").pathname);
  for (const path of ["/v0.1.0/", "/v0.1.0/wine/", "/v0.1.11/agents/"]) assert.ok(links.includes(path), path);
  // The videos are not in the checkout: packaging fetches the ones listed (fetch-showcase-videos.sh).
  const videos = (await readFile(resolve(root, "domain/agents/videos.sha256"), "utf8")).trim().split("\n").map(line => {
    assert.match(line, /^[0-9a-f]{64}  [\w.-]+\.mp4$/);
    return `videos/${line.slice(66)}`;
  });
  const media = [...page.matchAll(/(?:src|poster)="([^"]+)"/g)].map(([, path]) => path);
  assert.deepEqual(media.filter(path => path.endsWith(".mp4")).sort(), videos.sort());
  for (const path of media.filter(path => !/\.(?:mp4|mjs)$/.test(path))) {
    const bytes = await readFile(resolve(root, "domain/agents", path));
    assert.ok(bytes.length > 0 && bytes.length <= 25 * 1024 * 1024, `${path} must fit a Pages asset`);
  }
});

// Where each address that 0.1.11's pages led to is found from here on: the link on the front page, or
// on the page it leads to. The version's own folder stays beside the new one, and without a version
// each leads to the newest (rootPaths).
const before = {
  "": "", "images/": "images/", "agents/": "agents/", "docs/": "docs/", "custom/": "custom/", "sessions/": "sessions/",
  "changelog/": "changelog/", "licences/": "licences/", "default/": "default/", "landing/": "images/", "desktop/": "desktop/",
  "wine/": "wine/", "workspace/": "workspace/", "home-planner/": "home-planner/",
  "pi-local/": "images/", "deep-hedger/": "images/", "view/default/": "images/", "amy-index.txt": "images/",
};
test("every page of the release before is reached from the front page, and without a version", async t => {
  const root = await mkdtemp(resolve(tmpdir(), "dolly-reached-test-"));
  t.after(() => rm(root, { recursive: true, force: true }));
  const row = image => `<tr data-image="${image}"><th><a href="./${image}/">${image}</a></th><td><a href="./view/${image}/">Dollyfile</a></td></tr>`;
  const images = ["default", "landing", "desktop", "wine", "workspace", "home-planner", "pi-local", "deep-hedger"];
  await writeFile(resolve(root, "index.html"),
    (await readFile(new URL("../menu.html", import.meta.url), "utf8")).replace("<tbody>", `<tbody>${images.map(row).join("")}`));
  await writeFile(resolve(root, "llms.txt"), await readFile(new URL("../llms.txt", import.meta.url)));
  for (const page of [...images, "custom", "sessions", "changelog", "licences"]) {
    await mkdir(resolve(root, page));
    await writeFile(resolve(root, page, "index.html"), "<body></body>");
  }
  await packageDomain(root);
  const linked = async page => [...(await readFile(resolve(root, page, "index.html"), "utf8")).matchAll(/ href="([^"#]*)/g)]
    .map(([, href]) => new URL(href, `https://site.example/${page}`)).filter(({ origin }) => origin === "https://site.example").map(({ pathname }) => pathname.slice(1));
  const front = await linked(""), pages = rootPaths((await readdir(root, { recursive: true })));
  for (const [address, on] of Object.entries(before)) {
    if (address) assert.ok((on === address ? front : await linked(on)).includes(address), `${address} is not on ${on || "the front page"}`);
    if (on) assert.ok(front.includes(on), `${on} is not on the front page`);
    if (/^[\w-]*\/?$/.test(address)) assert.ok(pages.includes(address), `/${address} leads nowhere`);
  }
  // What starts there starts in a window.
  for (const page of ["images", "agents"]) {
    const text = await readFile(resolve(root, page, "index.html"), "utf8");
    assert.match(text, /src="\.\.\/site\/windows\.mjs"/);
    assert.ok(!new RegExp(`href="\\.\\./(?:${images.join("|")})/">`).test(text), page);
  }
  assert.match(await readFile(resolve(root, "llms.txt"), "utf8"), /\[Menu\]\(images\/\)/);
});

test("the domain's menu of images and its documents lead back to the front page, and to the files they name", async () => {
  const read = path => readFile(new URL(`../${path}`, import.meta.url), "utf8");
  const menu = await read("menu.html"), images = imagesPage(menu), documents = documentsPage(menu, await read("README.md"), "0.1.0");
  for (const link of ['href="../"', 'href="../agents/"', 'href="../licences/"', 'href="../site/icon.svg"']) assert.ok(images.includes(link), link);
  assert.ok(documents.includes('href="../"') && !documents.includes('"./'));
  const listed = [...documents.matchAll(/blob\/v0\.1\.0\/([^"#]+)"/g)].map(([, path]) => path);
  assert.ok(listed.includes("docs/architecture.md"));
  for (const path of listed) assert.ok(await read(path), path);
});

test("release seal covers complete file contents, rejects changes and symlinks", async t => {
  const site = await mkdtemp(resolve(tmpdir(), "dolly-release-test-"));
  t.after(() => rm(site, { recursive: true, force: true }));
  await mkdir(resolve(site, "release"));
  await writeFile(resolve(site, "index.html"), "old app");
  await writeFile(resolve(site, ".nojekyll"), "");
  const manifest = await siteManifest(site);
  assert.match(manifest, /  \.nojekyll\n/);
  await writeFile(resolve(site, "release/files.sha256"), manifest);
  await writeFile(resolve(site, "release/acceptance.txt"), "not an acceptance proof");
  assert.equal(await siteManifest(site), manifest);
  await writeFile(resolve(site, "index.html"), "new app");
  await assert.rejects(verifyRelease(site), /file manifest mismatch/);
  await writeFile(resolve(site, "index.html"), "old app");
  await writeFile(resolve(site, "extra.js"), "unlisted code");
  await assert.rejects(verifyRelease(site), /file manifest mismatch/);
  await rm(resolve(site, "extra.js"));
  await rm(resolve(site, "index.html"));
  await assert.rejects(verifyRelease(site), /file manifest mismatch/);
  await symlink(".nojekyll", resolve(site, "index.html"));
  await assert.rejects(siteManifest(site), /not a regular file/);
  for (const path of ["../outside", "/absolute", "a/../b", "a\\b", "a\nb"]) {
    await assert.rejects(fileManifest(site, [path]), /invalid release path/);
  }
});

test("source provenance includes uncommitted inputs but excludes local agent state", async t => {
  const source = await mkdtemp(resolve(tmpdir(), "dolly-release-source-"));
  t.after(() => rm(source, { recursive: true, force: true }));
  const git = (...args) => execFileSync("git", args, { cwd: source, stdio: "pipe" });
  git("init", "--quiet");
  await writeFile(resolve(source, "app.c"), "int main(void) {}\n");
  git("add", "app.c");
  await writeFile(resolve(source, "new.c"), "new source\n");
  for (const path of [".pi", ".pi-subagents", "work"]) {
    await mkdir(resolve(source, path));
    await writeFile(resolve(source, path, "private.txt"), "must not enter provenance");
  }
  const manifest = await sourceManifest(source);
  assert.match(manifest, /  app\.c\n/);
  assert.match(manifest, /  new\.c\n/);
  assert.doesNotMatch(manifest, /private/);
  await writeFile(resolve(source, "app.c"), "changed\n");
  assert.notEqual(await sourceManifest(source), manifest);
  await rm(resolve(source, "app.c"));
  assert.doesNotMatch(await sourceManifest(source), /  app\.c\n/);
  assert.equal(await readFile(resolve(source, ".pi/private.txt"), "utf8"), "must not enter provenance");
});

test("the release server serves the current release as deployed: its files under its version, each kept only as its digest", async t => {
  const releases = await mkdtemp(resolve(tmpdir(), "dolly-release-server-"));
  t.after(() => rm(releases, { recursive: true, force: true }));
  async function publish(version, text) {
    const stage = resolve(releases, "candidate");
    for (const path of ["release", "page", "docs", "default", "dist/packs"]) await mkdir(resolve(stage, path), { recursive: true });
    for (const [path, contents] of Object.entries({
      "page/version.mjs": `// The version.\nexport const DOLLY_VERSION = "${version}";\n`,
      "page/browser.mjs": text, "docs/browser-boundary.md": "boundary", "Dollyfile-system": "DOLLY 6\n",
      "llms.txt": "# Dolly\n\n- [default](default/): a shell\n",
      [`dist/packs/${"a".repeat(64)}.snapshot.gz`]: "compressed bytes", "index.html": "<html>menu</html>",
      "default/index.html": '<html><script src="../page/browser.mjs"></script><a href="../">menu</a></html>',
    })) await writeFile(resolve(stage, path), contents);
    const manifest = await siteManifest(stage);
    const digest = sha256(manifest);
    await writeFile(resolve(stage, "release/files.sha256"), manifest);
    await rename(stage, resolve(releases, digest));
    await symlink(digest, resolve(releases, "next"));
    await rename(resolve(releases, "next"), resolve(releases, "current"));
    return digest;
  }
  await publish("1.2.3", "old candidate");
  const server = createReleaseServer(releases);
  server.listen(0, "127.0.0.1");
  await once(server, "listening");
  t.after(() => new Promise(resolveClose => { server.closeAllConnections(); server.close(resolveClose); }));
  const origin = `http://127.0.0.1:${server.address().port}`;
  const get = path => fetch(origin + path, { redirect: "manual", signal: AbortSignal.timeout(5000) });
  const answer = async path => { const response = await get(path); return [response.status, response.headers.get("location")]; };
  assert.deepEqual(await answer("/"), [302, "/v1.2.3/"]);
  assert.deepEqual(await answer("/v1.2.3"), [308, "/v1.2.3/"]);
  assert.deepEqual(await answer("/v1.2.3/default"), [308, "/v1.2.3/default/"]);
  // The pages are the release's own: relative links, no rewriting.
  assert.equal(await (await get("/v1.2.3/")).text(), "<html>menu</html>");
  assert.match(await (await get("/v1.2.3/default/")).text(), /script src="\.\.\/page\/browser.mjs"/);
  assert.equal(await (await get("/v1.2.3/page/browser.mjs")).text(), "old candidate");
  assert.match((await get("/v1.2.3/Dollyfile-system")).headers.get("content-type"), /^text\/plain/);
  // The root speaks for the release's version, as a deployment's root does for its newest.
  assert.equal(await (await get("/robots.txt")).text(), "# Dolly\n#\n# - default /v1.2.3/default/: a shell\n\nUser-agent: *\nDisallow: /v1.2.3/dist/\n");
  assert.deepEqual(await answer("/llms.txt"), [302, "/v1.2.3/llms.txt"]);
  assert.deepEqual(await answer("/default/"), [302, "/v1.2.3/default/"]);
  // Nothing is served outside the version or the release.
  for (const path of ["/desktop/", "/page/browser.mjs", "/Dollyfile-system", "/v1.2.4/default/", "/v1.2.3/AGENTS.md", "/v1.2.3/programs/compiler.cpp",
    "/v1.2.3/docs/..%2fAGENTS.md", "/v1.2.3/docs/..%2fprograms%2fcompiler.cpp", "/v1.2.3/dist/..%2fAGENTS.md", "/v1.2.3/..%2f..%2fAGENTS.md"]) {
    assert.equal((await get(path)).status, 404, path);
  }
  // A candidate keeps its version while it changes: a file is asked for again
  // each time and kept while its digest is the same; nothing else is kept.
  for (const path of ["/v1.2.3/default/", "/v1.2.3/page/browser.mjs", `/v1.2.3/dist/packs/${"a".repeat(64)}.snapshot.gz`]) {
    const { headers } = await get(path), etag = headers.get("etag");
    assert.equal(headers.get("cache-control"), "no-cache", path);
    assert.match(etag, /^"[0-9a-f]{64}"$/, path);
    assert.equal((await fetch(origin + path, { headers: { "if-none-match": etag }, signal: AbortSignal.timeout(5000) })).status, 304, path);
  }
  assert.equal((await get("/nowhere")).headers.get("cache-control"), "no-store");
  // Ranges, which a video plays from.
  const part = await fetch(`${origin}/v1.2.3/page/browser.mjs`, { headers: { range: "bytes=4-7" }, signal: AbortSignal.timeout(5000) });
  assert.deepEqual([part.status, part.headers.get("content-range"), part.headers.get("content-length"), await part.text()],
    [206, "bytes 4-7/13", "4", "cand"]);
  const past = await fetch(`${origin}/v1.2.3/page/browser.mjs`, { headers: { range: "bytes=20-" }, signal: AbortSignal.timeout(5000) });
  assert.equal(past.status, 416);
  const current = await publish("1.2.3", "new candidate");
  assert.equal(await (await get("/v1.2.3/page/browser.mjs")).text(), "new candidate");
  await publish("1.3.0", "next version");
  assert.deepEqual(await answer("/"), [302, "/v1.3.0/"]);
  assert.equal((await get("/v1.2.3/default/")).status, 404);
  const next = await readlink(resolve(releases, "current"));
  await writeFile(resolve(releases, next, "page/browser.mjs"), "tampered");
  assert.equal((await get("/v1.3.0/page/browser.mjs")).status, 404);
  // Publishing takes the seal of an accepted release: this one was never accepted.
  await assert.rejects(publishRelease(resolve(releases, next), releases), /acceptance is missing/);
  assert.equal(await readlink(resolve(releases, "current")), next);
  assert.notEqual(current, next);
});
