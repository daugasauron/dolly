import assert from "node:assert/strict";
import { execFile as execFileCallback } from "node:child_process";
import { mkdtemp, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import { promisify } from "node:util";
import { encodeSnapshotRecords } from "../page/snapshot-records.mjs";
import { secretsIn, secretsInImage } from "../scripts/secrets.mjs";
import { sha256 } from "../scripts/sha256.mjs";

const execFile = promisify(execFileCallback);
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

test("a commit's search stops at every private key's header that ends its line", async () => {
  const directory = await mkdtemp(join(tmpdir(), "dolly-secrets-git-"));
  const git = (...args) => execFile("git", ["-C", directory, "-c", "user.name=t", "-c", "user.email=t@example.com", ...args]);
  const search = range => execFile(process.execPath, [join(import.meta.dirname, "../scripts/secrets.mjs"), "commits", range], { cwd: directory });
  const key = pem("RSA ", base64), marked = mark => key.replace(/^(?=.)/gm, mark);
  const held = [key, marked("  "), marked("// "), marked("# "), marked("> "), key.split("\n")[0], `${key.split("\n")[0]}\nQUJD\n`,
    pem("", "QUJD".repeat(8 * 1024)), key.replaceAll("\n", "\r\n")];
  try {
    await git("init", "-q");
    const commit = async text => { await writeFile(join(directory, "file"), text); await git("add", "file"); await git("commit", "-q", "-m", "change"); };
    await commit("start\n");
    for (const text of held) {
      await commit(text);
      await assert.rejects(search("HEAD~1..HEAD"), ({ code, stderr }) => code === 1 && /a private key/.test(stderr), `added: ${JSON.stringify(text.slice(0, 60))}`);
      await commit("nothing\n");
      await assert.rejects(search("HEAD~1..HEAD"), ({ code, stderr }) => code === 1 && /a private key/.test(stderr), "removed");
    }
    await commit(`a parser's "${key.split("\n")[0]}" within its line\n`);
    await search("HEAD~1..HEAD");
  } finally { await rm(directory, { recursive: true, force: true }); }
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
