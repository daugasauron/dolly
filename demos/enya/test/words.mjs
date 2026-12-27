// A folder that stands for an image's files, for the finders' tests of words.txt: the lists of the recipes, and amy's
// index as a site has it. Usage: node demos/enya/test/words.mjs AMY-INDEX.TXT ROOT, then words ROOT words.txt (words.mojo,
// here and in demos/shakira/test).
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname } from "node:path";

const [index, root] = process.argv.slice(2);
const put = (path, text) => {
  mkdirSync(dirname(root + path), { recursive: true });
  writeFileSync(root + path, text);
};
const file = (recipe, path) => readFileSync(new URL(`../../${recipe}`, import.meta.url), "utf8")
  .split(`FILE ${path}\n`)[1].match(/^(?:    .*\n)+/)[0].replaceAll(/^    /gm, "");

for (const [recipe, path] of [["enya/Dollyfile-amy-guide", "/usr/share/amy/guide"], ["cher/Dollyfile-cher-apps", "/usr/share/cher/apps"],
  ["desktop/Dollyfile-amy-categories", "/usr/share/amy-categories/categories"], ["shakira/Dollyfile-shakira", "/etc/shakira/programs"]])
  put(path, file(recipe, path));
const listed = readFileSync(index, "utf8").trimEnd().split("\n").map(line => line.split("\t")[0].split(" "))
  .map(([name, , , ...about]) => `${name} - ${about.join(" ")}\n`).join("");
for (const path of ["/tmp/enya/.list", "/tmp/shakira/amy"]) put(path, listed);
