// Every tile home shows has an icon it reads (a PNG or an SVG): the landing's own, or amy's categories'.
// Usage: node --test demos/landing/icons.test.mjs
import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
import test from "node:test";

const read = path => readFileSync(new URL(path, import.meta.url), "utf8");
const tiles = recipe => [...recipe.matchAll(/^    (\S+) \| /gm)].map(match => match[1]);

test("every tile of the landing has an icon", () => {
  const home = read("Dollyfile-landing-home"), categories = read("../desktop/Dollyfile-amy-categories");
  const icons = new Set([...categories.matchAll(/ \/usr\/share\/amy-categories\/icons\/(\S+)\.(?:png|svg)$/gm)].map(match => match[1]));
  for (const file of readdirSync(new URL("icons", import.meta.url))) icons.add(file.replace(/\.svg$/, ""));
  for (const [, name] of read("prepare-sources.sh").matchAll(/"\$\{staging\}\/(\S+)\.png"; do/g)) icons.add(name);
  const missing = [...tiles(home), ...tiles(categories)].filter(name => !icons.has(name));
  assert.deepEqual(missing, []);
});
