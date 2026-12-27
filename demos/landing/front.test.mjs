// The front page (sites/slopshare.dev/index.html): what it opens exists, and it is whole without a program.
// Usage: node --test demos/landing/front.test.mjs
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import test from "node:test";
import { PROGRAM_IMAGE } from "../../scripts/package-domain.mjs";
import { pageList } from "./page-list.mjs";

const read = path => readFileSync(new URL(path, import.meta.url), "utf8");
const page = read("../../sites/slopshare.dev/index.html");
const windows = [...page.matchAll(/<a [^>]*href="\.\/([^"/#]+)\/(?:#([^"]*))?"[^>]* data-window=/g)];
const programs = new Set([read("../cher/Dollyfile-cher-apps"), read("../program/Dollyfile-program")]
  .flatMap(recipe => [...recipe.matchAll(/^    ["']?([a-z0-9-]+)\|/gm)].map(([, name]) => name)));

test("every window opens an image the site has, or a program that one starts", () => {
  const images = new Set(read("../../config/domain-pages-images.txt").split(/\s+/));
  assert.ok(windows.length > 0);
  for (const [, image, tile] of windows) {
    assert.ok(images.has(image), image);
    if (tile !== undefined) assert.ok(image === PROGRAM_IMAGE && programs.has(tile), tile);
  }
});

test("no two of them open the same address", () => {
  const addresses = windows.map(([, image, tile]) => tile ? `${image}#${tile}` : image);
  assert.deepEqual(addresses.filter((address, index) => addresses.indexOf(address) !== index), []);
});

test("every picture is there, with a size that keeps its place", () => {
  for (const [image] of page.matchAll(/<img [^>]*>/g)) {
    assert.match(image, / width="\d+" height="\d+"/, image);
    for (const [, path] of image.matchAll(/[" ]\.\/(front\/[^" ]*)/g))
      assert.ok(existsSync(new URL(`../../sites/slopshare.dev/${path}`, import.meta.url)), path);
  }
});

test("the program's list has every card and link of the page, each by a name of its own", () => {
  const lines = pageList(page).trim().split("\n"), tiles = lines.filter(line => line.startsWith("tile ")).map(line => line.slice(5).split("|"));
  assert.deepEqual(tiles.map(([link]) => link), windows.map(([, image, tile]) => tile ? `${image}-${tile}` : image));
  for (const [link, program, , name, words] of tiles) {
    assert.ok(name && words, link);
    if (program !== "-") assert.ok(programs.has(program), program);
  }
  const names = [...tiles.map(([link]) => link), ...lines.filter(line => line.startsWith("foot ")).map(line => line.slice(5).split("|")[0])];
  assert.equal(new Set(names).size, names.length);
  for (const name of names) assert.match(name, /^[a-z0-9-]{1,32}$/);
});
