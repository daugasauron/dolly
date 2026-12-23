// The layout of a site dolly-build writes (scripts/site-version.mjs): what is code is in a folder named by its
// contents, what a page fetches is where it was, and a page the build cannot give its folder's name stops the build.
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

test("init's page: code goes into the folder, what the page fetches stays", async () => {
  const directory = await site({ "index.html": await init("index.html"), "main.mjs": await init("main.mjs"), "theme.json": "{}", "page.css": "", "icon.svg": "",
    "workspace.json": "[]", "workspace/tool.mjs": "a file of the workspace" });
  const name = await version(directory);
  assert.match(name, versionFolder);
  assert.deepEqual((await files(directory)).filter(path => !path.startsWith(name)),
    ["icon.svg", "index.html", "page.css", "theme.json", "workspace.json", "workspace/tool.mjs"]);
  for (const path of [...Object.keys(dolly), "main.mjs", "theme.json"]) assert.ok((await files(join(directory, name))).includes(path), path);
  assert.ok(!(await files(join(directory, name))).some(path => path.startsWith("workspace")), "the sandbox's files are there once");
  const html = await readFile(join(directory, "index.html"), "utf8");
  assert.ok(html.includes(`src="./${name}/main.mjs"`) && html.includes('href="./page.css"'));
});

test("the folder's name is what it holds: not the time, the place or the order", async () => {
  const one = await site({ "index.html": page, "main.mjs": "1", "helper.mjs": "2" }), two = join(work, "elsewhere");
  await cp(one, two, { recursive: true });
  await utimes(join(two, "main.mjs"), 1, 1);
  const name = await version(one);
  assert.equal(await version(two), name);
  assert.notEqual(await version(await site({ "index.html": page, "main.mjs": "1", "helper.mjs": "3" })), name);
});

test("a page of the project's own: an inline script, a page in a directory, a classic script", async () => {
  const directory = await site({ "index.html": "<script type=module>import { boot } from \"./dolly/page/browser.mjs\";\nimport { image } from './image/index.mjs';</script><script src='lib.js?1'></script>",
    "lib.js": "", "data.js": "fetched", "more/about.html": '<script type="module" src="../main.mjs"></script><a href="./index.html#top">', "main.mjs": "" });
  const name = await version(directory), html = await readFile(join(directory, "index.html"), "utf8");
  assert.ok(html.includes(`"./${name}/dolly/page/browser.mjs"`) && html.includes(`'./${name}/image/index.mjs'`) && html.includes(`'./${name}/lib.js?1'`), html);
  assert.equal(await readFile(join(directory, "more/about.html"), "utf8"), `<script type="module" src="../${name}/main.mjs"></script><a href="./index.html#top">`);
  assert.deepEqual((await files(directory)).filter(path => !path.startsWith(name)), ["data.js", "index.html", "more/about.html"]);
});

test("what the build cannot name, or a script would no longer find, stops it with a sentence", async () => {
  const refused = async (files, sentence) => assert.rejects(version(await site(files)), ({ message }) => sentence.test(message) || assert.fail(message));
  await refused({ "index.html": "<script type=module src=./main.mjs></script>", "main.mjs": "" }, /^public\/index\.html: \.\/main\.mjs: name it as in src="\.\/main\.mjs"/);
  await refused({ "index.html": '<script type="module" src="/main.mjs"></script>', "main.mjs": "" }, /^public\/index\.html: \/main\.mjs: name it/);
  await refused({ "index.html": "<p>Hello</p>", "main.mjs": "" }, /names no script of the page: write <script/);
  for (const line of ['new Worker("./worker.mjs", { type: "module" })', "fetch('./dolly/dist/dolly.wasm')", 'new URL("./dolly/host/nena/module.json", location.href)',
    "new URL(`./dolly/host/${name}/module.json`, document.baseURI)"]) {
    await refused({ "index.html": page, "main.mjs": `\n${line};`, "worker.mjs": "" }, /^public\/main\.mjs:2: ".*import\.meta\.url/);
  }
  await version(await site({ "index.html": page, "main.mjs": 'new Worker(new URL("./worker.mjs", import.meta.url)); fetch("./theme.json"); navigator.serviceWorker.register("./coi-serviceworker.js");', "worker.mjs": "", "theme.json": "" }));
});
