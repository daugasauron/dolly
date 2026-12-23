// A built site's own version folder. A browser may keep a file for days without asking, so two versions of a site
// that share names can meet in one page. What a page loads as code, Dolly's files, the image and the page's modules, is
// therefore in a folder named by the digest of all it holds, whose names every import, Worker and wasm file in it
// inherits; index.html alone names the folder. A page of an earlier version finds its own files or none.
import { createHash } from "node:crypto";
import { createReadStream } from "node:fs";
import { cp, mkdir, readdir, readFile, rename, rm, writeFile } from "node:fs/promises";
import { join, posix, relative, sep } from "node:path";

export const versionFolder = /^[0-9a-f]{16}$/;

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

// SITE holds the files of public/, whose code names Dolly's files and the image, DIRECTORIES beside them: "./main.mjs",
// "./dolly/page/browser.mjs". Resolves to what gives the site its version once the directories are there too: they go into
// the folder, and so does a copy of public/, whose modules find beside them what they found before, without the sandbox's
// own files in workspace/ and skills/. The root keeps what a page fetches: all of public/ but the modules and the scripts
// its pages name. Throws where a name would not be found again, before anything is built.
export async function siteVersion(site, directories) {
  const held = new Set(directories), texts = new Map();
  const own = (await filesOf(site)).filter(path => !/^(?:workspace|skills)(?:\/|\.json$)/.test(path));
  for (const path of own.filter(path => /\.(?:html|m?js)$/.test(path))) texts.set(path, await readFile(join(site, path), "utf8"));
  const pages = [...texts.keys()].filter(path => path.endsWith(".html"));
  const beside = (page, name) => posix.normalize(posix.join(posix.dirname(page), name));
  const modules = new Set([...texts.keys()].filter(path => path.endsWith(".mjs")));
  for (const page of pages) {
    for (const [, name] of texts.get(page).matchAll(/<script\b[^>]*\bsrc=["']([^"':?#]+)["'?#]/g)) if (own.includes(beside(page, name))) modules.add(beside(page, name));
  }
  const moved = path => held.has(path.split("/")[0]) || modules.has(path);

  // A script's fetch, Worker or location finds a file beside the page, where these no longer are.
  for (const [path, text] of texts) {
    if (path.endsWith(".html")) continue;
    for (const [index, line] of text.split("\n").entries()) {
      for (const [, , called, , against] of line.matchAll(/\b(?:(?:fetch|Worker|register|addModule)\(\s*(["'`])([^"'`]+)\1|new URL\(\s*(["'`])([^"'`]+)\3\s*,\s*(?:window\.|document\.)?(?:location|baseURI))/g)) {
        const name = called ?? against;
        if (moved(posix.normalize(name.split("${")[0]))) {
          throw new Error(`public/${path}:${index + 1}: "${name}" is found beside the script, not beside the page: write new URL("./...", import.meta.url) for it`);
        }
      }
    }
  }

  const unnamed = "VERSION-OF-THE-SITE", names = [...modules].map(path => posix.basename(path)).concat("dolly/page/browser.mjs", "image/index.mjs");
  const left = new RegExp(`[\\w./-]*(?<![\\w-])(?:${names.map(name => name.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")).join("|")})\\b`);
  let named = 0;
  for (const page of pages) {
    const text = texts.get(page).replace(/((?:src|href)=)?(["'])([^"'\s<>?#]+)((?:[?#][^"'\s<>]*)?\2)/g, (whole, attribute, quote, name, rest) => {
      const target = beside(page, name);
      if (!(attribute || /^\.\.?\//.test(name)) || /^\/|:/.test(name) || !moved(target)) return whole;
      named++;
      const from = posix.relative(posix.dirname(page), `${unnamed}/${target}`);
      return `${attribute ?? ""}${quote}${from.startsWith("../") ? from : `./${from}`}${rest}`;
    });
    const [missed] = text.replace(/<!--[^]*?-->/g, "").replace(new RegExp(`${unnamed}/[^"']*`, "g"), "").match(left) ?? [];
    if (missed) throw new Error(`public/${page}: ${missed}: name it as in src="./main.mjs", or "./dolly/page/browser.mjs" in an import, so that the build can put its version's folder there`);
    texts.set(page, text);
  }
  if (!named) throw new Error('public/index.html names no script of the page: write <script type="module" src="./main.mjs"></script>');

  return async () => {
    const folder = join(site, unnamed);
    await mkdir(folder);
    for (const directory of held) await rename(join(site, directory), join(folder, directory));
    for (const path of own) await cp(join(site, path), join(folder, path));
    for (const path of modules) await rm(join(site, path));
    const version = await digest(folder);
    await rename(folder, join(site, version));
    for (const page of pages) await writeFile(join(site, page), texts.get(page).replaceAll(unnamed, version));
    return version;
  };
}
