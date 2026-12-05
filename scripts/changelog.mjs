import { escapeHtml } from "./render-dollyfile-view.mjs";
import { menuPage } from "./image-menu.mjs";

// CHANGELOG.md as the site's changelog page. After its title, each release, newest first, is a
// heading "## VERSION (DATE)", DATE "unreleased" until its release dates it, and its items: "- "
// lines that may continue on indented lines, with `code` their one markup.
export function renderChangelogPage(menu, changelog) {
  const releases = [];
  for (const [index, line] of changelog.trimEnd().split("\n").entries()) {
    const heading = /^## (\d+\.\d+\.\d+) \((\d{4}-\d{2}-\d{2}|unreleased)\)$/.exec(line);
    const items = releases.at(-1)?.items;
    if (heading) releases.push({ version: heading[1], date: heading[2], items: [] });
    else if (items && line.startsWith("- ")) items.push(line.slice(2));
    else if (items?.length && /^ {2}\S/.test(line)) items.push(`${items.pop()} ${line.trim()}`);
    else if (index && line) throw new Error(`CHANGELOG.md:${index + 1}: neither a release's heading nor its item`);
  }
  const markup = text => escapeHtml(text).replace(/`([^`]+)`/g, "<code>$1</code>");
  const dated = date => date === "unreleased" ? date : `<time datetime="${date}">${date}</time>`;
  const main = `<main>
      <p><a href="../">← Dolly</a></p>
      <h1>Changelog</h1>
${releases.map(({ version, date, items }) => `      <h2 id="v${version}">${version} · ${dated(date)}</h2>
      <ul class="changes">
${items.map(item => `        <li>${markup(item)}</li>`).join("\n")}
      </ul>`).join("\n")}
    </main>`;
  return menuPage(menu, "Changelog", main,
    ".changes { max-width: 47rem; padding-left: 1.5rem; list-style: square; } .changes li { margin-bottom: 0.5rem; } code { font: inherit; color: #f2d45c; }");
}
