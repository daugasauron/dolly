// The guide's rows (Dollyfile-amy-guide's /usr/share/amy/guide) and what the recipes say of their packages.
// Usage: node demos/enya/guide.mjs [DIST]   writes the megabytes a package's install fetches beside cher, of DIST's snapshots
import { readFileSync, readdirSync, writeFileSync } from "node:fs";
import { basename, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const root = fileURLToPath(new URL("../../", import.meta.url));
const recipe = resolve(root, "demos/enya/Dollyfile-amy-guide");
const text = readFileSync(recipe, "utf8");
const [head, body, tail] = text.split(/(?<=^FILE \/usr\/share\/amy\/guide\n)((?:    .*\n)+)/m);

// { name, group, about, words, megabytes, use }, a row each.
export const rows = body.trimEnd().split("\n").map(line => {
  const [name, group, about, words, megabytes, ...use] = line.slice(4).split("|");
  return { name, group, about, words, megabytes, use: use.join("|") };
});

// Every package's recipe, by name: what it installs, and the commands it exports.
export const packages = new Map([root, ...readdirSync(resolve(root, "demos"), { recursive: true, withFileTypes: true })
  .filter(entry => entry.isDirectory()).map(entry => resolve(entry.parentPath, entry.name))]
  .flatMap(folder => readdirSync(folder).filter(file => /^Dollyfile-/.test(file)).map(file => readFileSync(resolve(folder, file), "utf8")))
  .flatMap(source => {
    const name = /^PACKAGE (\S+)$/m.exec(source)?.[1];
    return name ? [[name, {
      installs: [...source.matchAll(/^INSTALL +\S*Dollyfile-(\S+) /gm)].map(match => match[1]),
      tools: [...source.matchAll(/^(?:EXPORTS TOOL|FILE) +(?:\S+ +)?(\S+)$/gm)].map(match => basename(match[1])),
    }]] : [];
  }));

export const withInstalled = (name, seen = new Set()) => {
  if (!seen.has(name)) packages.get(seen.add(name) && name)?.installs.forEach(other => withInstalled(other, seen));
  return seen;
};

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const dist = resolve(process.argv[2] ?? resolve(root, "dist"));
  const here = new Set(["core", "posix", "amy", "nena", "transfer", "cher-session"].flatMap(name => [...withInstalled(name)]));
  const bytes = name => {
    try {
      return JSON.parse(readFileSync(resolve(dist, `dolly-${name}-system-snapshot.json`), "utf8"))
        .packs.reduce((sum, pack) => sum + pack.encodedByteLength, 0);
    } catch { return NaN; }
  };
  const measured = rows.map(row => {
    const fetched = [...withInstalled(row.name)].filter(name => !here.has(name)).reduce((sum, name) => sum + bytes(name), 0);
    if (Number.isNaN(fetched)) console.log(`${row.name}: ${dist} lacks a snapshot; ${row.megabytes || "nothing"} stays`);
    else if (row.group !== "app") row.megabytes = String(Math.ceil(fetched / 1e6));
    return `    ${[row.name, row.group, row.about, row.words, row.megabytes, row.use].join("|")}\n`;
  });
  writeFileSync(recipe, head + measured.join("") + tail);
}
