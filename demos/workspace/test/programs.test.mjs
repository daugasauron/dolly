import assert from "node:assert/strict";
import test from "node:test";
import { matching, oneColour, readCategories } from "../programs.js";

const categories = readCategories("Office\ngridcraft | GridCraft | !gridcraft\nevince | Evince\nTools\ntmux | tmux | tmux\n");
const packages = [
  { name: "libpng", description: "the PNG library" },
  { name: "gridcraft-sales", description: "GridCraft with a sample spreadsheet" },
  { name: "gridcraft", ...categories.get("gridcraft"), description: "a spreadsheet in Rust", opens: "window" },
  { name: "evince", ...categories.get("evince"), description: "documents: PDF and PostScript", opens: "window" },
];
const names = query => matching(query, packages).map(({ name }) => name);

test("A program that opens a window comes before a package that only mentions it", () => {
  assert.deepEqual(categories.get("gridcraft"), { title: "GridCraft", category: "Office" });
  assert.deepEqual(names("spreadsheet"), ["gridcraft", "gridcraft-sales"]);
  assert.deepEqual(names("PDF"), ["evince"]);
});

test("A category names its programs; every word asked must match", () => {
  assert.deepEqual(names("office").sort(), ["evince", "gridcraft"]);
  assert.deepEqual(names("rust spreadsheet"), ["gridcraft"]);
  assert.deepEqual(names("database"), []);
});

test("A window not drawn in yet is told from one with a single dot", () => {
  const window = Buffer.concat(Array(12).fill(Buffer.from([10, 20, 30, 255])));
  assert.equal(oneColour(window), true);
  window[46] = 31;
  assert.equal(oneColour(window), false);
});
