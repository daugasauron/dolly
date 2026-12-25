import assert from "node:assert/strict";
import { mkdtemp, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import { encodeSnapshotRecords } from "../page/snapshot-records.mjs";
import { secretsIn, secretsInImage } from "../scripts/secrets.mjs";
import { sha256 } from "../scripts/sha256.mjs";

const base64 = "QUJD".repeat(40), token = `sk-ant-${"a".repeat(30)}`;
const pem = (kind, body) => `-----BEGIN ${kind}PRIVATE KEY-----\n${body}\n-----END ${kind}PRIVATE KEY-----\n`;
const FILE = 2;

test("a credential is found by its shape, and what only names one is not", () => {
  for (const [text, count] of [
    [pem("", base64), 1], [pem("RSA ", base64.match(/.{1,64}/g).join("\n")), 1], [pem("", base64).replaceAll("\n", "\r\n"), 1],
    [pem("RSA ", `Proc-Type: 4,ENCRYPTED\nDEK-Info: AES,00\n\n${base64}`), 1], [`${token} ghp_${"a1".repeat(18)}`, 2],
    ["-----BEGIN PRIVATE KEY-----\n", 0], [pem("", ""), 0], [`sk-ant-not-a-real-key-${"a".repeat(20)}`, 0], ["sk-ant-abc", 0],
  ]) assert.equal(secretsIn(Buffer.from(text, "latin1")).length, count, JSON.stringify(text));
});

test("an image's search names the file, across the pieces it reads", async () => {
  const files = [["/a", Buffer.alloc(16 * 1024 * 1024 - 120)], ["/etc/key", Buffer.from(pem("", base64))], ["/etc/none", Buffer.from("text")],
    ["/z", Buffer.concat([Buffer.alloc(17 * 1024 * 1024), Buffer.from(token)])]];
  const directory = await mkdtemp(join(tmpdir(), "dolly-secrets-"));
  try {
    const bytes = encodeSnapshotRecords(new Map(files.map(([path, data]) => [path, { kind: FILE, data }])));
    await writeFile(join(directory, "dolly-fixture-system.snapshot"), bytes);
    await writeFile(join(directory, "dolly-fixture-system-snapshot.json"), JSON.stringify({ image: "fixture", byteLength: bytes.length, sha256: sha256(bytes) }));
    assert.deepEqual(await secretsInImage(directory, "fixture"), [["/etc/key", "a private key"], ["/z", "a token that begins sk-ant-"]]);
  } finally { await rm(directory, { recursive: true, force: true }); }
});
