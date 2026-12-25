// A built site's version folder. A browser may keep a file for days without asking, so two versions of a site that
// share names can meet in one page. Dolly's files, the image's index and the modules the pages start are therefore in
// a folder named by the digest of all it holds, whose names every import, Worker and wasm file in it inherits; the pages
// alone name the folder. A page of an earlier version finds its own files or none.
//
// The rule: Dolly, the image and what a page starts with <script type="module"> are in the folder alone. Everything
// else of public/ stays at the root as it is written, and the folder has a copy of what a module may ask for beside
// itself: every script, and each file a script imports or names with import.meta.url. The packs stay at the root, in
// image/dist/packs/: their names are digests already, and a version that has the same ones finds them there.
import { createHash } from "node:crypto";
import { createReadStream } from "node:fs";
import { cp, mkdir, readdir, readFile, rename, rm, writeFile } from "node:fs/promises";
import { join, posix, relative, sep } from "node:path";

export const versionFolder = /^[0-9a-f]{16}$/;
export const packsPath = "image/dist/packs";

const filesOf = async directory => (await readdir(directory, { recursive: true, withFileTypes: true })).filter(entry => entry.isFile())
  .map(entry => relative(directory, join(entry.parentPath, entry.name)).split(sep).join("/")).sort();

async function digest(directory) {
  const names = createHash("sha256");
  for (const path of await filesOf(directory)) {
    const bytes = createHash("sha256");
    for await (const chunk of createReadStream(join(directory, path))) bytes.update(chunk);
    names.update(`${path}\n${bytes.digest("hex")}\n`);
  }
  return names.digest("hex").slice(0, 16);
}

// The names in quotes in a script, by line, comments that have a line of their own left out: imported, named with
// import.meta.url, or given to a function that finds it, or starts it, beside the page.
const quoted = /(\bfrom\s*|\bimport\s*\(?\s*|\b(?:fetch|Worker|register|addModule)\(\s*)?(["'`])([^"'`\s]+)\2(\s*,\s*import\.meta\.url)?/g;
const namesIn = text => text.split("\n").flatMap((line, index) => /^\s*(?:\/\/|\/?\*)/.test(line) ? []
  : [...line.matchAll(quoted)].map(([, before = "", , name, against]) => ({ name, line: index + 1, call: /^(?!import)\w+/.exec(before)?.[0].replace("from", ""),
    beside: Boolean(against) || /^(?:from|import)/.test(before) })));

// SITE holds the files of public/, whose code names Dolly's files and the image, DIRECTORIES, as if they were beside
// them. Resolves to what gives the site its version once the directories are there too. Throws where a name would not
// be found again, before anything is built.
export async function siteVersion(site, directories) {
  const own = await filesOf(site), at = (from, name) => posix.normalize(posix.join(posix.dirname(from), name.split(/[?#]|\$\{/)[0]));
  const texts = new Map(), pages = [], scripts = [];
  for (const path of own.filter(path => /\.(?:html|m?js)$/.test(path) && !/^(?:workspace|agent|skills)\//.test(path))) {
    texts.set(path, await readFile(join(site, path), "utf8"));
    (path.endsWith(".html") ? pages : scripts).push(path);
  }
  const attribute = (tag, name) => { const [, one, two, bare] = new RegExp(`\\s${name}\\s*=\\s*(?:"([^"]*)"|'([^']*)'|([^\\s>]+))`, "i").exec(tag) ?? []; return one ?? two ?? bare; };
  const started = new Set(), beside = new Set();
  for (const page of pages) {
    for (const [, tag] of texts.get(page).matchAll(/<script\b([^>]*)>/gi)) {
      const source = attribute(tag, "src");
      if (!source || /^[a-z]+:|^\/\//i.test(source)) continue;
      const module = attribute(tag, "type") === "module";
      if (module && source.startsWith("/")) throw new Error(`public/${page}: src="${source}" is found from the server's root, not the site's: write src=".${source}"`);
      if (!module) beside.add(at(page, source));
      else if (own.includes(at(page, source))) started.add(at(page, source));
    }
    if (page.includes("/") && /<base\b/i.test(texts.get(page))) throw new Error(`public/${page}: <base> changes where its names lead: remove it, and write them from this page's folder`);
  }
  const moved = path => started.has(path) || directories.some(directory => path === directory ? directory !== "image" : path.startsWith(`${directory}/`));

  const found = new Map(scripts.map(path => [path, namesIn(texts.get(path))]));
  for (const [path, names] of found) for (const { name, call } of names) if (call && call !== "fetch") beside.add(at(path, name));
  const copied = new Set(scripts);
  for (const [path, names] of found) {
    for (const { name, line, call, beside: besideItself } of names) {
      const target = at(path, name), relativeName = /^\.\.?\//.test(name);
      if (besideItself) for (const file of own) if (file === target || (target.endsWith("/") && file.startsWith(target))) copied.add(file);
      if ((relativeName || call) && moved(target) && (!besideItself || beside.has(path))) {
        throw new Error(`public/${path}:${line}: "${name}" is not beside the page any more, but in the folder of the site's version. ` +
          `In a module write new URL("${name}", import.meta.url), and start a worker with new Worker(new URL("worker.js", import.meta.url)). ` +
          "A service worker or a script that is no module cannot name it");
      }
    }
  }

  const unnamed = "VERSION-OF-THE-SITE";
  let named = 0;
  for (const page of pages) {
    const inFolder = name => {
      const target = at(page, name);
      if (/^\/|^[a-z]+:/i.test(name) || !moved(target)) return name;
      named++;
      const path = posix.relative(posix.dirname(page), `${unnamed}/${target}`);
      return `${path.startsWith("../") ? "" : "./"}${path}${/[?#].*$/.exec(name)?.[0] ?? ""}`;
    };
    // The names in a tag's src and href, and those in quotes in a script the page holds.
    texts.set(page, texts.get(page)
      .replace(/(<[a-z][^>]*?\s(?:src|href)\s*=\s*)(?:(["'])([^"']*)\2|([^\s"'>]+))/gi, (whole, tag, quote = "", name, bare) => `${tag}${quote}${inFolder(name ?? bare)}${quote}`)
      .replace(/(<script\b[^>]*>)([^]*?)(?=<\/script>)/gi, (whole, tag, code) => tag + code.replace(/(["'])(\.\.?\/[^"'\s]+)\1/g, (string, quote, name) => `${quote}${inFolder(name)}${quote}`)));
  }
  if (!named) throw new Error('public/index.html starts no module of the page: write <script type="module" src="./main.mjs"></script>');

  return async () => {
    const folder = join(site, unnamed);
    await mkdir(folder);
    for (const directory of directories) await rename(join(site, directory), join(folder, directory));
    for (const path of copied) await cp(join(site, path), join(folder, path));
    for (const path of started) await rm(join(site, path));
    await mkdir(join(site, "image/dist"), { recursive: true });
    await rename(join(folder, packsPath), join(site, packsPath));
    const version = await digest(folder);
    await rename(folder, join(site, version));
    for (const page of pages) await writeFile(join(site, page), texts.get(page).replaceAll(unnamed, version));
    return version;
  };
}
