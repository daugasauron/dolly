// proxy.golang.org and sum.golang.org for a page, with one module of one Go file: the proxy's
// list, .info, .mod and .zip, and a checksum database whose only record is that module's, signed
// with a key made here (GOSUMDB=sumKey). Every other path of the two is a 404, as an unknown module's.
import { createHash, generateKeyPairSync, sign } from "node:crypto";
import { crc32 } from "node:zlib";

const sha256 = (...parts) => parts.reduce((hash, part) => hash.update(part), createHash("sha256")).digest();
// The h1: hash of a module's files, given in their names' order (golang.org/x/mod/sumdb/dirhash).
const h1 = files => `h1:${sha256(files.map(([name, text]) => `${sha256(text).toString("hex")}  ${name}\n`).join("")).toString("base64")}`;

// A zip of stored files.
function zip(files) {
  const locals = [], directory = [];
  let offset = 0;
  for (const [name, text] of files) {
    const data = Buffer.from(text), fields = Buffer.alloc(26);
    fields.writeUInt16LE(20, 0);
    fields.writeUInt16LE(0x21, 8); // 1 January 1980
    fields.writeUInt32LE(crc32(data), 10);
    fields.writeUInt32LE(data.length, 14);
    fields.writeUInt32LE(data.length, 18);
    fields.writeUInt16LE(name.length, 22);
    const local = Buffer.concat([Buffer.from("PK\x03\x04"), fields, Buffer.from(name), data]), rest = Buffer.alloc(14);
    rest.writeUInt32LE(offset, 10);
    directory.push(Buffer.from("PK\x01\x02\x14\x00"), fields, rest, Buffer.from(name));
    locals.push(local);
    offset += local.length;
  }
  const central = Buffer.concat(directory), end = Buffer.alloc(18);
  end.writeUInt16LE(files.length, 4);
  end.writeUInt16LE(files.length, 6);
  end.writeUInt32LE(central.length, 8);
  end.writeUInt32LE(offset, 12);
  return Buffer.concat([...locals, central, Buffer.from("PK\x05\x06"), end]);
}

export function moduleProxy(path, version, source) {
  const mod = `module ${path}\n\ngo 1.21\n`;
  const files = [["go.mod", mod], [`${path.split("/").at(-1)}.go`, source]].map(([name, text]) => [`${path}@${version}/${name}`, text]);
  // The log's one record, whose hash is the whole tree's (golang.org/x/mod/sumdb/tlog), and the
  // tree signed as a note (golang.org/x/mod/sumdb/note).
  const record = `${path} ${version} ${h1(files)}\n${path} ${version}/go.mod ${h1([["go.mod", mod]])}\n`;
  const recordHash = sha256("\0", record), tree = `go.sum database tree\n1\n${recordHash.toString("base64")}\n`;
  const { publicKey, privateKey } = generateKeyPairSync("ed25519"), name = "sum.golang.org";
  const key = Buffer.concat([Buffer.from([1]), publicKey.export({ type: "spki", format: "der" }).subarray(-32)]);
  const keyHash = sha256(`${name}\n`, key).subarray(0, 4);
  const signature = Buffer.concat([keyHash, sign(null, Buffer.from(tree), privateKey)]).toString("base64");
  const module = `https://proxy.golang.org/${path}/@v/`, answers = new Map([
    [`${module}list`, `${version}\n`],
    [`${module}${version}.info`, JSON.stringify({ Version: version, Time: "2026-01-01T00:00:00Z" })],
    [`${module}${version}.mod`, mod],
    [`${module}${version}.zip`, zip(files)],
    [`https://${name}/lookup/${path}@${version}`, `0\n${record}\n${tree}\n\u2014 ${name} ${signature}\n`],
    [`https://${name}/tile/8/0/000.p/1`, recordHash],
  ]), requests = [];
  return {
    sumKey: `${name}+${keyHash.toString("hex")}+${key.toString("base64")}`, requests,
    answer: page => page.route(/^https:\/\/(proxy|sum)\.golang\.org\//, route => {
      const url = route.request().url(), body = answers.get(url);
      requests.push(url);
      return route.fulfill({ status: body === undefined ? 404 : 200, body: body ?? "not found", headers: { "access-control-allow-origin": "*" } });
    }),
  };
}
