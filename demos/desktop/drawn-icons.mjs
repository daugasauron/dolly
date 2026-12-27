// The category view's icons for projects whose sources ship none, as PNGs: Pi's logo drawn from its
// four by four grid (pi-logo.ts in pi-coding-agent, MIT), and Codex's prompt mark ">_" (its
// terminal's, which has no logo) in the desktop's colours.
// Usage: node demos/desktop/drawn-icons.mjs DIRECTORY
import { writeFileSync } from "node:fs";
import { pathToFileURL } from "node:url";
import { crc32, deflateSync } from "node:zlib";

// A PNG of a grid of colour names, each cell `scale` pixels square; "." is transparent.
export function png(rows, colours, scale) {
  const width = rows[0].length * scale, height = rows.length * scale;
  const raw = Buffer.alloc(height * (width * 4 + 1));
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const colour = colours[rows[Math.floor(y / scale)][Math.floor(x / scale)]];
      if (colour) raw.set([...colour, 255], y * (width * 4 + 1) + 1 + x * 4);
    }
  }
  const chunk = (type, data) => {
    const body = Buffer.concat([Buffer.from(type), data]), length = Buffer.alloc(4), crc = Buffer.alloc(4);
    length.writeUInt32BE(data.length);
    crc.writeUInt32BE(crc32(body));
    return Buffer.concat([length, body, crc]);
  };
  const header = Buffer.alloc(13);
  header.writeUInt32BE(width, 0);
  header.writeUInt32BE(height, 4);
  header.set([8, 6, 0, 0, 0], 8);
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk("IHDR", header),
    chunk("IDAT", deflateSync(raw, { level: 9 })), chunk("IEND", Buffer.alloc(0))]);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const directory = process.argv[2];
  writeFileSync(`${directory}/pi.png`, png(["ccc.", "b.c.", "bb.y", "b..y"],
    { c: [228, 138, 122], b: [79, 142, 179], y: [234, 182, 93] }, 16));
  writeFileSync(`${directory}/codex.png`, png([
    "gggggggggggggggg",
    "gggggggggggggggg",
    "gggggggggggggggg",
    "ggaagggggggggggg",
    "gggaaggggggggggg",
    "ggggaagggggggggg",
    "gggggaaggggggggg",
    "ggggaagggggggggg",
    "gggaaggggggggggg",
    "ggaagggggggggggg",
    "gggggggggggggggg",
    "ggggggggaaaaaagg",
    "ggggggggaaaaaagg",
    "gggggggggggggggg",
    "gggggggggggggggg",
    "gggggggggggggggg",
  ], { g: [0x30, 0x30, 0x2e], a: [0xf2, 0xd4, 0x5c] }, 4));
}
