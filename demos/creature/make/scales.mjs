// scales.mjs OUT.png: the skin that grows where clay was drawn out: scales in a tile that repeats. Red and green: the slope, blue: how deep in a crease, alpha: each scale's own shade.
import { deflateSync, crc32 } from "node:zlib"; import { writeFileSync } from "node:fs";
const size = 512, cells = 11; let seed = 7; const dice = () => (seed = seed * 48271 % 2147483647) / 2147483647;
const seeds = Array.from({ length: cells * cells }, (_, i) => [(i % cells + 0.5 + (dice() - 0.5) * 0.95) / cells, (Math.floor(i / cells) + 0.5 + (dice() - 0.5) * 0.95) / cells, dice()]);
const wrap = d => d - Math.round(d), height = new Float32Array(size * size), shade = new Float32Array(size * size), crease = new Float32Array(size * size);
for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) {
  // Edges that wander a little, or it is a honeycomb.
  const u = x / size + 0.008 * Math.sin(2 * Math.PI * (3 * y / size + 0.2) + 2 * Math.sin(2 * Math.PI * 2 * x / size)), v = y / size + 0.008 * Math.sin(2 * Math.PI * (4 * x / size));
  let a = 9, b = 9, which = 0;
  for (let i = 0; i < seeds.length; i++) { const d = Math.hypot(wrap(u - seeds[i][0]), wrap(v - seeds[i][1])); if (d < a) { b = a; a = d; which = i; } else if (d < b) b = d; }
  const edge = (b - a) * cells, s = Math.min(1, edge / 0.55), i = y * size + x;
  height[i] = Math.sqrt(1 - (1 - s) ** 2) + 0.12 * Math.max(0, 1 - a * cells * 1.6); crease[i] = Math.max(0, 1 - edge / 0.22); shade[i] = seeds[which][2];
}
const raw = Buffer.alloc((size * 4 + 1) * size), at = (x, y) => height[((y + size) % size) * size + (x + size) % size], byte = v => Math.max(0, Math.min(255, Math.round(v * 255)));
for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) { const to = y * (size * 4 + 1) + 1 + x * 4, i = y * size + x;
  raw[to] = byte(0.5 + (at(x + 2, y) - at(x - 2, y)) * 1.1); raw[to + 1] = byte(0.5 + (at(x, y + 2) - at(x, y - 2)) * 1.1); raw[to + 2] = byte(crease[i]); raw[to + 3] = byte(0.02 + 0.98 * shade[i]); }
const part = (name, body) => { const all = Buffer.concat([Buffer.from(name), body]), out = Buffer.alloc(all.length + 8); out.writeUInt32BE(body.length); all.copy(out, 4); out.writeUInt32BE(crc32(all), all.length + 4); return out; };
const head = Buffer.alloc(13); head.writeUInt32BE(size); head.writeUInt32BE(size, 4); head.set([8, 6, 0, 0, 0], 8);
writeFileSync(process.argv[2], Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), part("IHDR", head), part("IDAT", deflateSync(raw, { level: 9 })), part("IEND", Buffer.alloc(0))]));
