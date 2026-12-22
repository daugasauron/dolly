// An XPM icon as the PNG home reads (NetSurf's sources ship its icon as XPM alone).
// Usage: node demos/landing/xpm-to-png.mjs ICON.xpm ICON.png
import { readFileSync, writeFileSync } from "node:fs";
import { png } from "../desktop/drawn-icons.mjs";

const [, , from, to] = process.argv;
const [size, ...lines] = [...readFileSync(from, "utf8").matchAll(/"([^"]*)"/g)].map(match => match[1]);
const [width, , count, letters] = size.trim().split(/\s+/).map(Number);
const named = { black: "#000000", gray100: "#FFFFFF" }, colours = {};
for (const line of lines.slice(0, count)) {
  const word = /\bc\s+(\S+)/.exec(line.slice(letters))[1], colour = named[word] ?? word;
  if (colour === "None") continue;
  if (!/^#[0-9A-F]{6}$/i.test(colour)) throw new Error(`${from}: colour ${colour}`);
  colours[line.slice(0, letters)] = colour.slice(1).match(/../g).map(hex => parseInt(hex, 16));
}
writeFileSync(to, png(lines.slice(count).map(row =>
  Array.from({ length: width }, (_, x) => row.slice(x * letters, (x + 1) * letters))), colours, 1));
