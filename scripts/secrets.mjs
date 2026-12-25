#!/usr/bin/env node
// Finds what looks like a credential: a provider's token by its shape, and a private key that is not a published test key of an
// upstream's (config/public-test-keys.txt, by the SHA-256 of its PEM block). Says where, never what.
//   node scripts/secrets.mjs commits RANGE      the commits of a git range, their messages and changes
//   node scripts/secrets.mjs images DIRECTORY   the files of every image a dist/ holds
import { spawn } from "node:child_process";
import { readdir, readFile } from "node:fs/promises";
import { join } from "node:path";
import { scanSnapshotRecords } from "../page/snapshot-records.mjs";
import { withSnapshot } from "./image-snapshot.mjs";
import { sha256 } from "./sha256.mjs";

// Each shape after the text it begins with, which is looked for first. An AWS access key ID is AKIA and 16
// base32 characters; Pillow's ImageFont.py has AKIA in base64.
const tokens = [["sk-ant-", "[A-Za-z0-9_-]{20,}"], ["sk-or-v1-", "[0-9a-f]{32,}"], ["sk-proj-", "[A-Za-z0-9_-]{20,}"],
  ...[..."pousr"].map(kind => [`gh${kind}_`, "[A-Za-z0-9]{36}"]), ["github_pat_", "[A-Za-z0-9_]{40,}"], ["AKIA", "[A-Z2-7]{16}"],
  ...[..."baprs"].map(kind => [`xox${kind}-`, "[A-Za-z0-9-]{20,}"])].map(([start, rest]) => [start, new RegExp(`^${start}${rest}`)]);
const keyHeader = "PRIVATE KEY-----", keyBytes = 16 * 1024;
const publicKeys = new Set((await readFile(new URL("../config/public-test-keys.txt", import.meta.url), "utf8"))
  .split("\n").map(line => line.slice(0, 64)));

// Whether TEXT, from a PEM header on, is a private key: a header that ends its line (GLib's parser keeps one as a string that ends in
// NUL), an END line within 16 KiB (shared-mime-info's magic names PKCS#8 files by a header alone) and base64 between them, after an
// encrypted one's "Name: value" lines (a PEM parser's string table holds the two lines with nothing between).
export function privateKey(text) {
  const [, block] = /^(-----BEGIN [A-Z ]*PRIVATE KEY-----[\x00-\x1f\x7f]?\n[^]*?-----END [A-Z ]*PRIVATE KEY-----)/.exec(text) ?? [];
  if (!block) return false;
  const body = block.split("\n").slice(1, -1).map(line => line.replaceAll("\0", "")).filter(line => !line.includes(":")).join("").replace(/\s/g, "");
  return /^[A-Za-z0-9+/=]{64,}$/.test(body) && !publicKeys.has(sha256(Buffer.from(`${block}\n`, "latin1")));
}

// Whether TEXT, from a PEM header on, is one that ends its line: in a commit that is enough, since a diff's marks, a comment's
// or a quote's stand before each line of the key, and a cut-off or removed one was a key too.
export const privateKeyHeader = text => /^-----BEGIN [A-Z ]*PRIVATE KEY-----[\x00-\x1f\x7f]?(?:\n|$)/.test(text);

// What is found in BYTES before END, as [offset, what], with ISKEY's rule for a private key. A test's own token says that it is one: not-a-real-key.
export function secretsIn(bytes, isKey = privateKey, end = bytes.length) {
  const found = [];
  const at = (text, visit) => { for (let index = bytes.indexOf(text); index >= 0 && index < end; index = bytes.indexOf(text, index + 1)) visit(index); };
  for (const [start, shape] of tokens) at(start, index => {
    const [token] = shape.exec(bytes.latin1Slice(index, Math.min(bytes.length, index + 256))) ?? [];
    if (token && !token.includes("not-a-real-key")) found.push([index, `a token that begins ${start}`]);
  });
  at(keyHeader, index => {
    const [begin] = /-----BEGIN [A-Z ]*$/.exec(bytes.latin1Slice(Math.max(0, index - 256), index)) ?? [];
    if (!begin) return;
    const offset = index - begin.length;
    if (isKey(bytes.latin1Slice(offset, Math.min(bytes.length, offset + keyBytes)))) found.push([offset, "a private key"]);
  });
  return found.sort(([left], [right]) => left - right);
}

// Reads PIECES in turn, each with the end of the one before it, so that nothing is cut in two; visits [offset, what].
const overlap = 2 * keyBytes;
async function search(pieces, isKey, visit) {
  let held = Buffer.alloc(0), position = 0;
  for await (const piece of pieces) {
    held = Buffer.concat([held, piece]);
    const end = held.length - overlap;
    if (end <= 0) continue;
    for (const [offset, what] of secretsIn(held, isKey, end)) visit(position + offset, what);
    held = held.subarray(end);
    position += end;
  }
  for (const [offset, what] of secretsIn(held, isKey)) visit(position + offset, what);
}

// The files of IMAGE that hold one, as [file, what]: IMAGE as DIRECTORY holds it (image-snapshot.mjs), which throws if it can't be read whole.
export const secretsInImage = (directory, image) => withSnapshot(directory, image, async snapshot => {
  const found = [];
  await search(snapshot.chunks(), privateKey, (offset, what) => found.push([offset, what]));
  if (!found.length) return [];
  const files = [...(await scanSnapshotRecords(snapshot.chunks(), () => false)).records];
  return found.map(([at, what]) => [files.findLast(([, { offset }]) => offset <= at)?.[0] ?? "a path", what]);
});

// Every image DIRECTORY's catalog names or a file of it is of, so that none is left out.
async function imagesIn(directory) {
  const named = JSON.parse(await readFile(join(directory, "dolly-images.json"), "utf8")).images.map(({ image }) => image);
  const held = (await readdir(directory)).map(name => /^dolly-(.+)-system(?:-snapshot\.json|\.snapshot)$/.exec(name)?.[1]).filter(Boolean);
  const images = [...new Set([...named, ...held])].sort();
  if (!images.length) throw new Error(`${directory} holds no image`);
  return images;
}

async function secretsInCommits(range) {
  const git = spawn("git", ["log", "-p", "--cc", "--text", "--format=commit %H%n%B", range], { stdio: ["ignore", "pipe", "inherit"] });
  const ended = new Promise((resolve, reject) => git.once("close", status => status === 0 ? resolve() : reject(new Error(`git log ${range} failed`))));
  const found = [];
  await search(git.stdout, privateKeyHeader, (offset, what) => found.push([`byte ${offset} of git log -p --cc --text ${range}`, what]));
  await ended;
  return found;
}

if (process.argv[1] === import.meta.filename) {
  const [command, source, ...rest] = process.argv.slice(2);
  if (!["commits", "images"].includes(command) || !source || rest.length) throw new Error("usage: secrets.mjs commits RANGE | images DIRECTORY");
  const searches = command === "commits" ? [[source, () => secretsInCommits(source)]] :
    (await imagesIn(source)).map(image => [image, () => secretsInImage(source, image)]);
  for (const [name, look] of searches) for (const [where, what] of await look()) {
    console.error(`dolly: ${name}: ${where} holds ${what}`);
    process.exitCode = 1;
  }
  if (command === "images") console.log(`dolly: searched ${searches.length} images for credentials`);
}
