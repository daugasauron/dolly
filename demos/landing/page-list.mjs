// What home shows, from the front page itself (sites/slopshare.dev/index.html), so that the two say the same: a line each,
//   lead TEXT, quiet TEXT      the words under the name
//   start|cards|tiles NAME     a group, and how its tiles look; note TEXT, what is said under its name
//   tile LINK|PACKAGE|PICTURE|NAME|WORDS   LINK the page's name for it (site/front.mjs), PACKAGE what runs it here, - for none
//   foot LINK|NAME             a link at the end
// Usage: node demos/landing/page-list.mjs > LIST
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";
import { linkName } from "../../site/front-links.mjs";

const text = html => html.replace(/<[^>]*>/g, "").replaceAll("&amp;", "&").replace(/\s+/g, " ").trim();
const attribute = (tag, name) => new RegExp(` ${name}="([^"]*)"`).exec(tag)?.[1];

export function pageList(page) {
  const lines = [];
  const header = /<header>(.*?)<\/header>/s.exec(page)[1].replace(/<noscript>.*?<\/noscript>/s, "");
  for (const [, tag, words] of header.matchAll(/<p([^>]*)>(.*?)<\/p>/gs))
    if (!tag.includes("jump")) lines.push(`${tag.includes("quiet") ? "quiet" : "lead"} ${text(words)}`);
  const main = /<main>(.*?)<\/main>/s.exec(page)[1];
  for (const [, , name, , note, kind, cards] of main.matchAll(/<h2([^>]*)>(.*?)<\/h2>\s*(<p[^>]*>(.*?)<\/p>\s*)?<div class="([^"]*)">(.*?)<\/div>/gs)) {
    lines.push(`${kind.includes("start") ? "start" : kind.includes("cards") ? "cards" : "tiles"} ${text(name)}`);
    if (note) lines.push(`note ${text(note)}`);
    for (const [, tag, inside] of cards.matchAll(/<a ([^>]*)>(.*?)<\/a>/gs)) {
      const href = attribute(` ${tag}`, "href"), program = /^\.\/program\/#(.+)$/.exec(href)?.[1];
      const picture = /src="\.\/front\/([^"]+)"/.exec(inside)?.[1] ?? "-";
      const [, bold, words] = /<b>(.*?)<\/b>\s*<(?:span|small)>(.*?)<\/(?:span|small)>/s.exec(inside);
      lines.push(`tile ${linkName(href)}|${attribute(` ${tag}`, "data-here") ?? program ?? "-"}|${picture}|${text(bold)}|${text(words)}`);
    }
  }
  const footer = /<footer>(.*?)<\/ul>/s.exec(page)[1];
  for (const [, href, name] of footer.matchAll(/<a href="([^"]*)">(.*?)<\/a>/g)) lines.push(`foot ${linkName(href)}|${text(name)}`);
  return `${lines.join("\n")}\n`;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href)
  process.stdout.write(pageList(readFileSync(new URL("../../sites/slopshare.dev/index.html", import.meta.url), "utf8")));
