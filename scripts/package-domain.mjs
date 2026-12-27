#!/usr/bin/env node
// What the domain's site (slopshare.dev) adds to a staged release: its front page and the demo
// videos page (sites/slopshare.dev), the menu of images then at images/, an index of the documents,
// and the videos among the links href@0 offers (site/links.json) on each page that has them.
import { cp, mkdir, readdir, readFile, writeFile } from "node:fs/promises";
import { dirname, resolve } from "node:path";
import { pathToFileURL } from "node:url";
import { DOLLY_VERSION } from "../page/version.mjs";
import { webgpuBrowsers } from "../site/webgpu-browsers.mjs";

const attribute = text => text.replaceAll("&", "&amp;").replaceAll("<", "&lt;").replaceAll(">", "&gt;").replaceAll('"', "&quot;");
const text = attribute_ => attribute_.replaceAll("&quot;", '"').replaceAll("&lt;", "<").replaceAll("&gt;", ">").replaceAll("&amp;", "&");
// A page's links with MORE before and over them.
const withLinks = (page, more) => page.replace(/ data-links="([^"]*)"/, (_, json) =>
  ` data-links="${attribute(JSON.stringify({ ...more, ...JSON.parse(text(json)), ...more }))}"`);

// Images that are whole workspaces of their own, which the front page names beside the menu.
const workspaces = { "home-planner": "Home planner", workspace: "Workspace with an agent" };
const workspaceLinks = images => Object.fromEntries(Object.entries(workspaces).filter(([image]) => images.includes(image))
  .map(([image, text]) => [image, { href: `${image}/`, text }]));

// The links the domain's pages offer beside the site's: the workspaces among IMAGES, the videos, and
// the menu, which has moved.
export const domainLinks = (images = []) => ({ ...workspaceLinks(images), videos: { href: "agents/", text: "Recordings" },
  images: { href: "images/", text: "Every image of this release" } });

// PAGE, one folder below the site's root, with its links to IMAGES opened in windows (site/windows.mjs).
export const inWindows = (page, images) => page.replace(/<a href="\.\.\/([a-z0-9-]+)\/(#[a-z0-9-]+)?">/g, (link, name, program = "") =>
  images.includes(name) ? `<a href="../${name}/${program}" data-window="${name}">` : link)
  .replace("</body>", '  <script type="module" src="../site/windows.mjs"></script>\n  </body>');

// The recordings' page in the front page's own look: FRONT's style, found from one folder below.
export const recordingsPage = (page, front) => page.replace("<!-- front-style -->", () => /<style>.*?<\/style>/s.exec(front)[0].replaceAll('"./', '"../'));

// The image that runs one program by its name in the address: the front page writes "./program/#python".
export const PROGRAM_IMAGE = "program";
// Of its cards those stay whose image is among IMAGES, a program's only where the one that runs it is too; a
// section without a card goes, with the link to it. REPORT gets a line for each card left out.
export function frontPage(page, images, report = console.log) {
  const cards = page.replace(/\n *<a [^>]*href="\.\/(program\/#)?([a-z0-9-]+)\/?"[^>]* data-window[^>]*>.*?<\/a>/gs, (card, program, image) => {
    const absent = [image, ...program ? [PROGRAM_IMAGE] : []].find(needed => !images.includes(needed));
    if (absent) report(`front page: no card for ${image}, ${absent === image ? "its image" : `the image ${absent}`} is not in this release`);
    return absent ? "" : card;
  });
  const sections = cards.replace(/\n *<section>(?:(?!<a ).)*?<\/section>/gs, "");
  const gone = [];
  return sections.replace(/\n *<nav [^>]*(?:id|aria-labelledby)="([a-z]+)"[^>]*>(?:(?!<a ).)*?<\/nav>/gs, (_, id) => (gone.push(id), ""))
    .replace(/<a href="#([a-z]+)">[^<]*<\/a> ?/g, (link, id) => gone.includes(id) ? "" : link)
    .replaceAll('"./program/#', `"./${PROGRAM_IMAGE}/#`);
}

// The release's menu (its index.html) as the domain's images/index.html.
export function imagesPage(menu) {
  if (!menu.includes("<!-- site-links -->")) throw Error("index is missing the site-links marker");
  const images = [...menu.matchAll(/ data-image="([a-z0-9-]+)"/g)].map(([, image]) => image);
  return inWindows(menu.replaceAll('"./', '"../').replace("<!-- site-links -->",
    '<p><a href="../">Front page →</a> · <a href="../agents/">Recordings →</a></p>'), images);
}

// The documents of README.md's table in the menu's look, each as GitHub shows it at VERSION's tag; the
// files themselves lie beside this page for who reads Markdown (llms.txt).
export function documentsPage(menu, readme, version) {
  const rows = readme.split("## Docs")[1].split("\n## ")[0].split("\n").filter(line => line.startsWith("| ["));
  if (!rows.length) throw Error("README.md lists no documents");
  const at = `https://github.com/daugasauron/dolly/blob/v${version}/`;
  const linked = cell => attribute(cell.trim()).replace(/`([^`]*)`/g, "<code>$1</code>").replace(/\[([^\]]+)\]\(([^)]+)\)/g, (_, name, path) => `<a href="${at}${path}">${name}</a>`);
  return `${menu.slice(0, menu.indexOf("<body>")).replaceAll('"./', '"../').replace(/<title>.*<\/title>/, "<title>Documents · Dolly</title>")}<body>
    <main>
      <p><a href="../">Dolly →</a></p>
      <h1>Documents</h1>
      <dl>
${rows.map(row => row.split("|").slice(1, 3)).map(([name, about]) => `        <dt>${linked(name)}</dt><dd>${linked(about)}</dd>`).join("\n")}
      </dl>
    </main>
  </body>
</html>
`;
}

// A demo's own page (demos/IMAGE/public/) stands at its image's address, in place of the ordinary
// page. It names the runtime and the images from there ("../host/..."): a version has a folder of its own. Its
// <main id="dolly"> gets the ordinary page's records of the image, so that the release's check is one for all pages.
export async function ownPages(site, images, demos = new URL("../demos/", import.meta.url)) {
  for (const image of images) {
    const folder = new URL(`${image}/public/`, demos), files = await readdir(folder).catch(() => []);
    if (!files.includes("index.html")) continue;
    for (const file of files.filter(file => /\.(?:html|m?js|css)$/.test(file))) {
      const rooted = /(?:(?:src|href)=|from |import |import\(|url\()["']?\/(?!\/)[^\s"')]*/.exec(await readFile(new URL(file, folder), "utf8"));
      if (rooted) throw Error(`demos/${image}/public/${file}: ${rooted[0]} is found from the server's root, not the site's: write it from "../"`);
    }
    const address = resolve(site, image, "index.html"), own = await readFile(new URL("index.html", folder), "utf8");
    const records = / data-image-records="[^"]*"/.exec(await readFile(address, "utf8"))?.[0], place = '<main id="dolly"';
    if (!records || own.split(place).length !== 2 || own.includes("data-image-records")) {
      throw Error(`demos/${image}/public/index.html: needs one ${place}> for the image's records, which packaging writes`);
    }
    await cp(folder, resolve(site, image), { recursive: true });
    await writeFile(address, own.replace(place, () => place + records));
  }
}

// The demos that cannot run without WebGPU, by the front page's cards marked data-needs-webgpu: image and picture.
export const webgpuDemos = front => [...front.matchAll(/<a [^>]*href="\.\/([a-z0-9-]+)\/"[^>]* data-needs-webgpu[^>]*><img src="\.\/([^"]+)"/g)]
  .map(([, image, picture]) => ({ image, picture }));

// PAGE, a demo's own, as one that asks for a graphics adapter before anything of the demo is fetched (site/needs-webgpu.mjs);
// PICTURE is its still one.
export function needsWebgpu(page, picture) {
  const kept = /<meta [^>]*>|<title>.*?<\/title>|<link rel="icon"[^>]*>/gs;
  // Firefox reads ahead in a template too and fetches the scripts it finds by their src.
  const demo = page.replace(kept, "").replace(/<!doctype html>|<\/?(?:html|head|body)\b[^>]*>/g, "").replace(/(<script [^>]*?)\bsrc=/g, "$1data-src=").trim();
  return `<!doctype html>
<html lang="en">
  <head>
    ${page.match(kept).join("\n    ")}
    <link rel="stylesheet" href="../site/needs-webgpu.css">
  </head>
  <body>
    <template id="demo">${demo}</template>
    <main class="no-webgpu"><img src="../${picture}" alt="">
      <p hidden><span>This demo needs WebGPU, and this browser gives none here. ${webgpuBrowsers}</span>
        <a href="../" data-back>Back to all demos</a></p></main>
    <script type="module" src="../site/needs-webgpu.mjs"></script>
  </body>
</html>
`;
}

// The site's own pages over SITE, and a line for each card the front page lost for want of its image.
export async function packageDomain(site) {
  const lost = [];
  const domain = new URL("../sites/slopshare.dev/", import.meta.url), read = path => readFile(new URL(path, domain), "utf8");
  const images = (await readdir(site, { withFileTypes: true })).filter(entry => entry.isDirectory()).map(({ name }) => name);
  const menu = await readFile(resolve(site, "index.html"), "utf8");
  for (const folder of ["agents", "front"]) {
    await cp(new URL(folder, domain), resolve(site, folder), { recursive: true, force: false, errorOnExist: true });
  }
  const listed = [...menu.matchAll(/ data-image="([a-z0-9-]+)"/g)].map(([, image]) => image);
  const pages = { "index.html": frontPage(await read("index.html"), listed, line => lost.push(line)), "images/index.html": imagesPage(menu),
    "docs/index.html": documentsPage(menu, await read("../../README.md"), DOLLY_VERSION) };
  pages["agents/index.html"] = inWindows(recordingsPage(await read("agents/index.html"), pages["index.html"]), listed);
  const sessions = await readFile(resolve(site, "sessions/index.html"), "utf8").catch(() => null);
  if (sessions) pages["sessions/index.html"] = inWindows(sessions, listed);
  const about = await readFile(resolve(site, "llms.txt"), "utf8").catch(() => null);
  if (about) pages["llms.txt"] = about.replace("- [Menu](./): every image",
    "- [Front page](./): demos and programs, each opens in a window over the page\n- [Menu](images/): every image");
  for (const [path, page] of Object.entries(pages)) {
    await mkdir(dirname(resolve(site, path)), { recursive: true });
    await writeFile(resolve(site, path), page);
  }
  for (const entry of await readdir(site, { withFileTypes: true })) {
    const route = resolve(site, entry.name, "index.html");
    const page = entry.isDirectory() ? await readFile(route, "utf8").catch(() => null) : null;
    if (page?.includes(' data-links="')) await writeFile(route, withLinks(page, domainLinks(images)));
  }
  await ownPages(site, images);
  for (const { image, picture } of webgpuDemos(await read("index.html")).filter(({ image }) => images.includes(image))) {
    const address = resolve(site, image, "index.html");
    await writeFile(address, needsWebgpu(await readFile(address, "utf8"), picture));
  }
  return lost;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  if (!process.argv[2]) throw Error("usage: package-domain.mjs STAGED_SITE");
  const lost = await packageDomain(process.argv[2]);
  if (lost.length) throw Error(lost.join("\n"));
}
