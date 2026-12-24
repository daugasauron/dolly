// Every tile home shows says what it is (/usr/share/landing/about), short enough for a phone's tile.
// Usage: node --test demos/landing/about.test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const read = path => readFileSync(new URL(path, import.meta.url), "utf8");
const file = (recipe, path) => new RegExp(`^FILE ${path}\n((?:    .*\n)+)`, "m").exec(recipe)[1];
const rows = text => [...text.matchAll(/^    (\S+) \| ([^|\n]+)/gm)].map(match => [match[1], match[2].trim()]);

test("every tile says what it is", () => {
  const home = read("Dollyfile-landing-home"), about = new Map(rows(file(home, "/usr/share/landing/about")));
  const tiles = [file(home, "/usr/share/landing/first"),
    file(read("../desktop/Dollyfile-amy-categories"), "/usr/share/amy-categories/categories")].flatMap(rows).map(([name]) => name);
  assert.deepEqual([...about.keys()].sort(), tiles.sort());
  for (const [name, words] of about) assert.ok(words.length <= 15, `${name}: ${words}`);
});
