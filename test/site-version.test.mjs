// The layout of a site dolly-build writes (scripts/site-version.mjs): Dolly, the image's index and the modules a page
// starts are in a folder named by its contents, the packs and what a page fetches are where they were, and a name
// that would not be found any more stops the build.
import assert from "node:assert/strict";
import { cp, mkdir, mkdtemp, readdir, readFile, rm, utimes, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import test from "node:test";
import { siteVersion, versionFolder } from "../scripts/site-version.mjs";

const work = await mkdtemp(join(tmpdir(), "dolly-site-"));
test.after(() => rm(work, { recursive: true }));
let count = 0;
const dolly = { "dolly/page/browser.mjs": "export const boot = 1;", "dolly-host-save/save.mjs": "", "image/index.mjs": "", "image/dist/packs/a.snapshot.gz": "pack" };
const init = async file => readFile(new URL(`../scripts/dolly-build-init/public/${file}`, import.meta.url), "utf8");
const page = '<script type="module" src="./main.mjs"></script>';
async function site(files) {
  const directory = join(work, String(++count));
  return write(directory, files);
}
async function write(directory, files) {
  for (const [path, text] of Object.entries(files)) {
    await mkdir(dirname(join(directory, path)), { recursive: true });
    await writeFile(join(directory, path), text);
  }
  return directory;
}
// As dolly-build does: public/ is read first, then Dolly's files and the image come beside it.
async function version(directory) {
  const give = await siteVersion(directory, ["dolly", "dolly-host-save", "image"]);
  await write(directory, dolly);
  return give();
}
const files = async directory => (await readdir(directory, { recursive: true, withFileTypes: true })).filter(entry => entry.isFile())
  .map(entry => join(entry.parentPath, entry.name).slice(directory.length + 1)).sort();

const pack = "image/dist/packs/a.snapshot.gz";
const rootOf = async (directory, name) => (await files(directory)).filter(path => !path.startsWith(name) && path !== pack);
const inFolder = async (directory, name) => (await files(join(directory, name))).filter(path => !/^(?:dolly|image)/.test(path));

test("init's page: code goes into the folder, what the page fetches and the packs stay", async () => {
  const directory = await site({ "index.html": await init("index.html"), "main.mjs": await init("main.mjs"), "saves.mjs": await init("saves.mjs"), "theme.json": "{}", "page.css": "", "icon.svg": "",
    "workspace.json": "[]", "workspace/tool.mjs": "a file of the workspace" });
  const name = await version(directory);
  assert.match(name, versionFolder);
  assert.deepEqual(await rootOf(directory, name), ["icon.svg", "index.html", "page.css", "saves.mjs", "theme.json", "workspace.json", "workspace/tool.mjs"]);
  assert.deepEqual(await inFolder(directory, name), ["main.mjs", "saves.mjs"]);
  const all = await files(directory);
  for (const path of Object.keys(dolly)) assert.ok(all.includes(path === pack ? path : `${name}/${path}`), path);
  const html = await readFile(join(directory, "index.html"), "utf8");
  assert.ok(html.includes(`src="./${name}/main.mjs"`) && html.includes('href="./page.css"'));
});

test("the folder's name is what it holds: not the time, the place, the order, or a file the page fetches", async () => {
  const one = await site({ "index.html": page, "main.mjs": "1", "helper.mjs": "2", "page.css": "a" }), two = join(work, "elsewhere");
  await cp(one, two, { recursive: true });
  await utimes(join(two, "main.mjs"), 1, 1);
  await writeFile(join(two, "page.css"), "b");
  const name = await version(one);
  assert.equal(await version(two), name);
  assert.notEqual(await version(await site({ "index.html": page, "main.mjs": "1", "helper.mjs": "3" })), name);
});

test("a page of the project's own: every spelling a page has for its module", async () => {
  for (const [written, found] of [["src=./main.mjs type=module", "src=./VERSION/main.mjs type=module"], ["type='module' src='main.mjs?1'", "type='module' src='./VERSION/main.mjs?1'"]]) {
    const directory = await site({ "index.html": `<p>We use main.mjs and "./dolly/page/browser.mjs".</p><script ${written}></script>`, "main.mjs": "" });
    const name = await version(directory);
    assert.equal(await readFile(join(directory, "index.html"), "utf8"), `<p>We use main.mjs and "./dolly/page/browser.mjs".</p><script ${found.replace("VERSION", name)}></script>`);
  }
  const directory = await site({ "index.html": `<base href="/app/"><script type="importmap">{"imports":{"dolly":"./dolly/page/browser.mjs"}}</script><script type=module>import { boot } from "dolly";
import { image } from './image/index.mjs';</script><script src='lib.js?1'></script>`, "lib.js": "", "more/about.html": '<script type="module" src="../main.mjs"></script><a href="../index.html#top">', "main.mjs": "" });
  const name = await version(directory), html = await readFile(join(directory, "index.html"), "utf8");
  assert.ok(html.includes(`"dolly":"./${name}/dolly/page/browser.mjs"`) && html.includes(`'./${name}/image/index.mjs'`) && html.includes("src='lib.js?1'"), html);
  assert.equal(await readFile(join(directory, "more/about.html"), "utf8"), `<script type="module" src="../${name}/main.mjs"></script><a href="../index.html#top">`);
  assert.deepEqual(await rootOf(directory, name), ["index.html", "lib.js", "more/about.html"]);
});

test("a module finds beside it what it asks for there, and the page what it had", async () => {
  const directory = await site({ "index.html": '<script type="module" src="./app.js"></script>', "helper.js": "", "worker.js": 'import "./dolly/page/browser.mjs";', "sw.mjs": "",
    "app.js": `// once: fetch("./app.js")
import "./helper.js"; import "./dolly/page/browser.mjs"; import list from "./workspace.json" with { type: "json" };
new Worker(new URL("./worker.js", import.meta.url), { type: "module" });
fetch(new URL(\`./art/\${name}.png\`, import.meta.url)); fetch("./logo.png"); fetch("./helper.js"); new Worker("./plain.js");
navigator.serviceWorker.register("./sw.mjs", { type: "module" }); navigator.serviceWorker.register("./coi-serviceworker.js");`,
    "plain.js": "", "art/a.png": "", "logo.png": "", "coi-serviceworker.js": "", "workspace.json": "[]" });
  const name = await version(directory);
  assert.deepEqual(await rootOf(directory, name), ["art/a.png", "coi-serviceworker.js", "helper.js", "index.html", "logo.png", "plain.js", "sw.mjs", "worker.js", "workspace.json"]);
  assert.deepEqual(await inFolder(directory, name), ["app.js", "art/a.png", "coi-serviceworker.js", "helper.js", "plain.js", "sw.mjs", "worker.js", "workspace.json"]);
});

test("a name that would not be found any more stops the build with a sentence", async () => {
  const refused = async (files, sentence) => assert.rejects(version(await site({ "index.html": page, "main.mjs": "", ...files })), ({ message }) => sentence.test(message) || assert.fail(message));
  await refused({ "index.html": '<script type="module" src="/main.mjs"></script>' }, /^public\/index\.html: .*write src="\.\/main\.mjs"/);
  await refused({ "index.html": "<p>Hello</p>" }, /starts no module of the page: write <script/);
  await refused({ "more/about.html": `<base href="../">${page}` }, /^public\/more\/about\.html: <base>/);
  for (const line of ["fetch('./dolly/dist/dolly.wasm')", 'fetch("image/dist/dolly-images.json")', 'const base = "./image/"; fetch(base + file)', 'fetch("./main.mjs")',
    'new URL("./dolly/host/nena/module.json", location.href)', "new URL(`./dolly/host/${name}/module.json`, document.baseURI)"]) {
    await refused({ "main.mjs": `\n${line};` }, /^public\/main\.mjs:2: ".*import\.meta\.url/);
  }
  // Scripts that run from beside the page, where Dolly is not.
  await refused({ "main.mjs": 'new Worker("./worker.js", { type: "module" })', "worker.js": 'import "./dolly/page/browser.mjs";' }, /^public\/worker\.js:1: .*new Worker\(new URL\("worker\.js", import\.meta\.url\)\)/);
  await refused({ "main.mjs": 'navigator.serviceWorker.register("./sw.js")', "sw.js": 'const files = ["./index.html", "./main.mjs"];' }, /^public\/sw\.js:1: "\.\/main\.mjs"/);
  await refused({ "index.html": `<script src="./old.js"></script>${page}`, "old.js": 'import("./dolly/page/browser.mjs")' }, /^public\/old\.js:1: /);
});
