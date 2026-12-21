#!/usr/bin/env node
import { cp, readdir, readFile, writeFile } from "node:fs/promises";
import { resolve } from "node:path";
import { pathToFileURL } from "node:url";

// The demo videos page, among the links href@0 offers (site/links.json) on each page that has them.
const videos = { href: "agents/", text: "Demo videos" };
const withVideos = page => page.replace(/ data-links="([^"]*)"/, (_, json) => {
  const links = JSON.parse(json.replaceAll("&quot;", '"').replaceAll("&lt;", "<").replaceAll("&gt;", ">").replaceAll("&amp;", "&"));
  const text = JSON.stringify({ videos, ...links });
  return ` data-links="${text.replaceAll("&", "&amp;").replaceAll("<", "&lt;").replaceAll(">", "&gt;").replaceAll('"', "&quot;")}"`;
});

export async function packageDomain(site) {
  const index = resolve(site, "index.html");
  const source = await readFile(index, "utf8");
  if (!source.includes("<!-- site-links -->")) throw Error("index is missing the site-links marker");
  await cp(new URL("../sites/slopshare.dev/agents", import.meta.url), resolve(site, "agents"),
    { recursive: true, force: false, errorOnExist: true });
  await writeFile(index, source.replace("<!-- site-links -->",
    '<p><a href="./agents/">Demo videos →</a></p>'));
  for (const entry of await readdir(site, { withFileTypes: true })) {
    const route = resolve(site, entry.name, "index.html");
    const page = entry.isDirectory() ? await readFile(route, "utf8").catch(() => null) : null;
    if (page?.includes(' data-links="')) await writeFile(route, withVideos(page));
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  if (!process.argv[2]) throw Error("usage: package-domain.mjs STAGED_SITE");
  await packageDomain(process.argv[2]);
}
