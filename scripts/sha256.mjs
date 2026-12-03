import { createHash } from "node:crypto";
import { createReadStream } from "node:fs";
import { open } from "node:fs/promises";

// What Node hashes or reads in one call is under 2 GiB: larger bytes go in pieces.
const piece = 2 ** 30;

// The lowercase hex SHA-256 of bytes or text, as recipes and records pin them.
export function sha256(bytes) {
  const hash = createHash("sha256");
  if (typeof bytes === "string" || bytes.length <= piece) hash.update(bytes);
  else for (let at = 0; at < bytes.length; at += piece) hash.update(bytes.subarray(at, at + piece));
  return hash.digest("hex");
}

// The same of a file of any size, read as a stream.
export async function sha256File(path) {
  const hash = createHash("sha256");
  for await (const chunk of createReadStream(path)) hash.update(chunk);
  return hash.digest("hex");
}

// A whole file of any size in one Buffer (readFile refuses 2 GiB and more).
export async function readLargeFile(path) {
  const file = await open(path);
  try {
    const { size } = await file.stat(), bytes = Buffer.allocUnsafe(size);
    for (let at = 0; at < size;) {
      const { bytesRead } = await file.read(bytes, at, Math.min(piece, size - at), at);
      if (bytesRead === 0) throw new Error(`${path} ended at ${at} of ${size} bytes`);
      at += bytesRead;
    }
    return bytes;
  } finally {
    await file.close();
  }
}
