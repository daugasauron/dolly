#!/usr/bin/env node
// What the domain's site (slopshare.dev) adds to a staged release: the demo videos page; the
// landing as its front page where the release has that image, the menu of images then at images/;
// and the videos among the links href@0 offers (site/links.json) on each page that has them.
import { cp, mkdir, readdir, readFile, writeFile } from "node:fs/promises";
import { resolve } from "node:path";
import { pathToFileURL } from "node:url";

const attribute = text => text.replaceAll("&", "&amp;").replaceAll("<", "&lt;").replaceAll(">", "&gt;").replaceAll('"', "&quot;");
const text = attribute_ => attribute_.replaceAll("&quot;", '"').replaceAll("&lt;", "<").replaceAll("&gt;", ">").replaceAll("&amp;", "&");
// A page's links with MORE before and over them.
const withLinks = (page, more) => page.replace(/ data-links="([^"]*)"/, (_, json) =>
  ` data-links="${attribute(JSON.stringify({ ...more, ...JSON.parse(text(json)), ...more }))}"`);

// Images that are whole workspaces of their own, which the front page names beside the menu.
const workspaces = { "home-planner": "Home planner", workspace: "Workspace with an agent" };
const workspaceLinks = images => Object.fromEntries(Object.entries(workspaces).filter(([image]) => images.includes(image))
  .map(([image, text]) => [image, { href: `${image}/`, text }]));

// The front page's own line under the running system: ordinary links, there before it starts,
// without JavaScript, and where it cannot start.
const line = images => `<nav class="credits" aria-label="This site">Dolly, a tribute to
      <a href="https://www.destroyallsoftware.com/talks/the-birth-and-death-of-javascript">The Birth &amp; Death of JavaScript</a> ·
      ${Object.values(workspaceLinks(images)).map(({ href, text }) => `<a href="./${href}">${text}</a> · `).join("")}<a href="./agents/">Demo videos</a> · <a href="./images/">Every image</a> ·
      <a href="./licences/">Licences and sources</a> · <a href="./changelog/">Changelog</a>
      <noscript> · This page runs a small computer in your browser; it needs JavaScript.</noscript></nav>`;

// The links the domain's pages offer beside the site's: the workspaces among IMAGES, the videos, and
// the menu where it has moved.
export const domainLinks = (moved, images = []) => ({ ...workspaceLinks(images), videos: { href: "agents/", text: "Demo videos" },
  ...moved ? { images: { href: "images/", text: "Every image of this release" } } : {} });

// The domain's pages that the release's menu (its index.html) and its landing route's page (or
// null) become, by their paths in the site, whose images are IMAGES.
export function domainPages(menu, landing, images = []) {
  if (!menu.includes("<!-- site-links -->")) throw Error("index is missing the site-links marker");
  if (landing === null) return { "index.html": menu.replace("<!-- site-links -->", '<p><a href="./agents/">Demo videos →</a></p>') };
  if (!landing.includes("</main>")) throw Error("the landing's page has no main element");
  return {
    "index.html": withLinks(landing.replaceAll('"../', '"./').replace("</main>", () => `</main>\n    ${line(images)}`), domainLinks(true, images)),
    "images/index.html": menu.replaceAll('"./', '"../')
      .replace("<!-- site-links -->", '<p><a href="../agents/">Demo videos →</a> · <a href="../">The landing →</a></p>'),
  };
}

export async function packageDomain(site) {
  const landing = await readFile(resolve(site, "landing/index.html"), "utf8").catch(() => null);
  const images = (await readdir(site, { withFileTypes: true })).filter(entry => entry.isDirectory()).map(({ name }) => name);
  const pages = domainPages(await readFile(resolve(site, "index.html"), "utf8"), landing, images);
  await cp(new URL("../sites/slopshare.dev/agents", import.meta.url), resolve(site, "agents"),
    { recursive: true, force: false, errorOnExist: true });
  if (landing !== null) await mkdir(resolve(site, "images"));
  for (const [path, page] of Object.entries(pages)) await writeFile(resolve(site, path), page);
  for (const entry of await readdir(site, { withFileTypes: true })) {
    const route = resolve(site, entry.name, "index.html");
    const page = entry.isDirectory() ? await readFile(route, "utf8").catch(() => null) : null;
    if (page?.includes(' data-links="')) await writeFile(route, withLinks(page, domainLinks(landing !== null, images)));
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  if (!process.argv[2]) throw Error("usage: package-domain.mjs STAGED_SITE");
  await packageDomain(process.argv[2]);
}
