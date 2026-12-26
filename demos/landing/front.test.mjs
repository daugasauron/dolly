// The front page (sites/slopshare.dev/index.html): what it opens exists, and it is whole without a program.
// Usage: node --test demos/landing/front.test.mjs
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import test from "node:test";
import { PROGRAM_IMAGE } from "../../scripts/package-domain.mjs";

const read = path => readFileSync(new URL(path, import.meta.url), "utf8");
const page = read("../../sites/slopshare.dev/index.html");
const windows = [...page.matchAll(/<a [^>]*href="\.\/([^"/#]+)\/(?:#([^"]*))?"[^>]* data-window=/g)];
const tiles = new Set([read("Dollyfile-landing-home"), read("../desktop/Dollyfile-amy-categories")]
  .flatMap(recipe => [...recipe.matchAll(/^    (\S+) \| /gm)].map(match => match[1])));

// Cards whose images are still to be merged for this release (tasks/20261225-083000-landing-page); packaging leaves
// such a card out with a line in its report. Empty before a release's freeze.
const awaited = new Set(["bell", "every-byte-land", "furor", "gorge", "windfield"]);

test("every window opens an image the site has, or a tile of the landing", () => {
  const images = new Set(read("../../config/domain-pages-images.txt").split(/\s+/));
  assert.ok(windows.length > 0);
  for (const image of awaited) assert.ok(!images.has(image) && windows.some(([, name]) => name === image), `${image} is awaited no more`);
  for (const [, image, tile] of windows) {
    if (awaited.has(image)) continue;
    assert.ok(images.has(image === "program" ? PROGRAM_IMAGE : image), image);
    if (tile !== undefined) assert.ok(["program", PROGRAM_IMAGE].includes(image) && tiles.has(tile), tile);
  }
});

test("every picture is there, with a size that keeps its place", () => {
  for (const [image] of page.matchAll(/<img [^>]*>/g)) {
    assert.match(image, / width="\d+" height="\d+"/, image);
    for (const [, path] of image.matchAll(/[" ]\.\/(front\/[^" ]*)/g))
      assert.ok(existsSync(new URL(`../../sites/slopshare.dev/${path}`, import.meta.url)), path);
  }
});
