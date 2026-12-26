// body.mjs FROM.creature TO.body: a creature's file with what the clay's shaders need: each point's neighbours in order round it.
// points, triangles; places float32 x3; colours uint8 x4; indices uint32 x3 a triangle; where each point's ring begins, uint32 and one
// more; the rings.
import { readFileSync, writeFileSync } from "node:fs";
const [from, to] = process.argv.slice(2), said = readFileSync(from), n = said.readInt32LE(0), corners = said.readInt32LE(4);
const slice = (at, size) => said.buffer.slice(said.byteOffset + at, said.byteOffset + at + size);
const places = new Float32Array(slice(8, n * 12)), faces = new Uint32Array(slice(8 + n * 24, corners * 4)), colours = new Uint8Array(slice(8 + n * 24 + corners * 4, n * 4));
// Its eyes: a middle each, behind what was painted as one (the colour's alpha), kept as the last two points, which no triangle has.
const normals = new Float32Array(slice(8 + n * 12, n * 12)), eyes = [0, 1].map(() => [0, 0, 0, 0]);
for (let i = 0; i < n; i++) if (colours[i * 4 + 3] > 128) { const eye = eyes[Number(places[i * 3] > 0)]; for (let k = 0; k < 3; k++) eye[k] += places[i * 3 + k] - normals[i * 3 + k] * 0.09; eye[3]++; }
const middles = new Float32Array(eyes.flatMap(([x, y, z, many]) => many ? [x / many, y / many, z / many] : [0, -99, 0]));
console.log("eyes", ...middles);
const next = Array.from({ length: n }, () => new Map());
for (let i = 0; i < corners; i += 3) for (let k = 0; k < 3; k++) next[faces[i + k]].set(faces[i + (k + 1) % 3], faces[i + (k + 2) % 3]);
let most = 0, torn = 0; const valence = {};
const rings = next.map(map => {
  const first = map.keys().next().value, ring = [];
  for (let at = first; at !== undefined && ring.length < map.size; at = map.get(at)) ring.push(at);
  if (ring.length !== map.size || map.get(ring.at(-1)) !== first) torn++;
  valence[ring.length] = (valence[ring.length] ?? 0) + 1; most = Math.max(most, ring.length); return ring;
});
const begins = new Uint32Array(n + 3); rings.forEach((ring, i) => { begins[i + 1] = begins[i] + ring.length; });
begins.fill(begins[n], n + 1);
writeFileSync(to, Buffer.concat([new Uint32Array([n + 2, corners / 3]), places, middles, colours, new Uint8Array(8), faces, begins, new Uint32Array(rings.flat())].map(a => Buffer.from(a.buffer, a.byteOffset, a.byteLength))));
console.log(to, n, corners / 3, "most", most, "torn", torn, JSON.stringify(valence));
