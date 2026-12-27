import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

// A pack goes to its decompressor in large pieces: DecompressionStream gives each piece's output as one
// buffer, and WebKit in an iPhone's room for memories runs out of buffers under 512 KiB (5cc136143).
test("a pack is decompressed in pieces of half a MiB or more", async () => {
  const page = await readFile(new URL("../page/packaged-snapshot.mjs", import.meta.url), "utf8");
  const [source] = /^function streamOf\([\s\S]*?^}\n/m.exec(page) ?? [];
  assert.ok(source, "page/packaged-snapshot.mjs has streamOf");
  const bytes = Uint8Array.from({ length: 5_000_000 }, (_, index) => index * 7919 >>> 3), pieces = [];
  for await (const piece of new Function(`${source}return streamOf;`)()(bytes)) pieces.push(piece);
  assert.ok(pieces.slice(0, -1).every(piece => piece.length >= 512 * 1024), `pieces of ${pieces[0].length} bytes`);
  assert.deepEqual(Buffer.concat(pieces), Buffer.from(bytes));
});
