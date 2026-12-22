// slopshare.dev's front page as the domain's packaging makes it (scripts/package-domain.mjs), served
// at the checkout's root: the landing runs there, from the root's own paths; under it the page's own
// line of ordinary links, each of which the site answers (the demo videos, the images' menu, the
// licences, the changelog, the home planner and the workspace); and the page's links by href hold them, the videos and the menu where it moved
// to, each offered at its place on the site.
// Usage: node demos/landing/test/front-browser.mjs [chromium|firefox ...]
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { domainPages } from "../../../scripts/package-domain.mjs";
import { browserTest } from "../../../test/browser.mjs";
import { arrive, shell } from "./landing.mjs";

const project = new URL("../../..", import.meta.url);
const read = path => readFile(new URL(path, project), "utf8");
// The pages the domain serves where the checkout serves others: its front page, the menu at
// images/, and the demo videos page.
async function domain(request, response, path, headers) {
  const page = path === "/agents" ? await read("sites/slopshare.dev/agents/index.html")
    : domainPages(await read("index.html"), await read("landing/index.html"), ["home-planner", "workspace"])[{ "": "index.html", "/images": "images/index.html" }[path]];
  if (page === undefined) return false;
  response.writeHead(200, { ...headers, "content-type": "text/html; charset=utf-8" });
  response.end(request.method === "HEAD" ? undefined : page);
  return true;
}

await browserTest("the domain's front page", { image: "landing", server: { handle: domain }, timeout: 300_000 }, async ({ server, open }) => {
  const started = Date.now();
  const { page } = await open({ prompt: null, path: "/", context: { viewport: { width: 1280, height: 800 } } });
  assert.equal(await page.evaluate(() => document.documentElement.dataset.image), "landing");
  const links = await page.locator("nav.credits a").evaluateAll(anchors => anchors.map(anchor => anchor.href));
  for (const path of ["agents/", "images/", "licences/", "changelog/", "home-planner/", "workspace/"]) {
    assert.ok(links.includes(`${server.origin}/${path}`), `the page's line links ${path}`);
    assert.equal(await page.evaluate(async url => (await fetch(url)).status, `${server.origin}/${path}`), 200, path);
  }
  await arrive(page, started, server);
  const listed = (await shell(page, "href")).output;
  assert.match(listed, /^videos\tDemo videos$/m);
  for (const [name, path] of [["home-planner", "home-planner/"], ["workspace", "workspace/"], ["videos", "agents/"], ["images", "images/"]]) {
    assert.equal((await shell(page, `href ${name}`)).status, 0, name);
    await page.waitForFunction(expected => __dolly.hrefOffer === expected, `${server.origin}/${path}`);
  }
  const opened = page.context().waitForEvent("page");
  await page.locator("#href-offer a").click();
  assert.equal((await opened).url(), `${server.origin}/images/`);
});
