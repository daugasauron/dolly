import assert from "node:assert/strict";
import { chmod, mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import dollyTools, { slop } from "../dolly-tools.js";

// The host stand-in for Dolly's Slop is found on PATH exactly like /bin/slop.
const root = await mkdtemp(join(tmpdir(), "dolly-pi-tools-"));
await writeFile(join(root, "slop"), '#!/bin/sh\nexec /bin/sh "$@"\n');
await chmod(join(root, "slop"), 0o755);
process.env.PATH = `${root}:${process.env.PATH}`;
test.after(() => rm(root, { recursive: true, force: true }));

const tools = new Map();
dollyTools({ on() {}, registerTool: (tool) => tools.set(tool.name, tool) });
const context = { cwd: root, sessionManager: { getSessionId: () => "test", getSessionFile() {} } };
const run = (name, input, signal, onUpdate) => tools.get(name).execute("call", input, signal, onUpdate, context);
// Acts once the call has shown output, however long the machine took to start the command.
const onOutput = (act) => ({ content }) => { if (content[0]?.text) act(); };
// Lets the call's 120 s pass at its first output; what the tool waits for afterwards is on the real clock again.
const timedOut = (t, command) => {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  return run("bash", { command, timeout: 120 }, undefined, onOutput(() => { t.mock.timers.tick(120_000); t.mock.timers.reset(); }));
};

test("Pi's Slop tool keeps upstream truncation and its full-output file", async () => {
  const result = await run("bash", { command: "seq 1 3000" });
  const [, fullOutput] = result.content[0].text.match(/\[Showing lines 1001-3000 of 3000\. Full output: (.+)\]$/);
  try {
    assert.equal(await readFile(fullOutput, "utf8"), Array.from({ length: 3000 }, (_, index) => `${index + 1}\n`).join(""));
  } finally { await rm(fullOutput); }
});

test("Pi's Slop tool reports exit status, cancellation and timeout after partial output", async (t) => {
  const failed = await run("bash", { command: "printf partial; exit 7" });
  assert.equal(failed.isError, true);
  assert.equal(failed.content[0].text, "partial\n\nCommand exited with code 7");
  const cancel = new AbortController();
  // A command that isn't ended says "late" after a minute.
  const goesOn = "printf partial; for i in $(seq 60); do sleep 1; done; printf late";
  await assert.rejects(run("bash", { command: goesOn }, cancel.signal, onOutput(() => cancel.abort())),
    /^Error: partial\n\nCommand aborted$/);
  await assert.rejects(timedOut(t, "printf partial; exec sleep 60"), /^Error: partial\n\nCommand timed out after 120 seconds$/);
});

test("A program left in the background holds neither the call nor its timeout", async (t) => {
  // Each program says its number and still runs when its call has ended.
  const left = ({ content }) => process.kill(Number(content[0].text.match(/^\d+$/m)[0]), "SIGKILL");
  left(await run("bash", { command: "sleep 60 & echo $!" }));
  await assert.rejects(timedOut(t, "sleep 60 & printf $!; exec sleep 60"), ({ message }) => {
    assert.match(message, /^\d+\n\nCommand timed out after 120 seconds$/);
    return left({ content: [{ text: message }] });
  });
  assert.equal((await run("bash", { command: 'printf %s "$GIT_EDITOR"' })).content[0].text, "true", "git opens no editor");
});

test("Slop output decodes interleaved stdout and stderr scalars independently", async () => {
  let output = "";
  const command = String.raw`printf '\343'; sleep .05; printf '\360\237' >&2; sleep .05; printf '\201\202'; sleep .05; printf '\230\200' >&2`;
  const { exitCode } = await slop.exec(command, root, { onData: (data) => { output += data; } });
  assert.equal(exitCode, 0);
  assert.deepEqual([...output].sort(), ["あ", "😀"]);
});

test("Pi's edit keeps bytes that are not UTF-8 and follows the session cwd", async () => {
  const mixed = (word) => Buffer.concat([Buffer.from("\uFEFFcafé ", "utf8"), Buffer.from("café \xff\xed\xa0\x80 ", "latin1"),
    Buffer.from(`${word}\r\n😀\r\n`)]);
  await writeFile(join(root, "mixed.txt"), mixed("old"));
  await run("edit", { path: "mixed.txt", edits: [{ oldText: "old", newText: "new" }] });
  assert.deepEqual(await readFile(join(root, "mixed.txt")), mixed("new"));
  const reserved = "old \u{10FF80}\n";
  await writeFile(join(root, "reserved.txt"), reserved);
  await assert.rejects(run("edit", { path: "reserved.txt", edits: [{ oldText: "old", newText: "new" }] }), /U\+10FF80/);
  assert.equal(await readFile(join(root, "reserved.txt"), "utf8"), reserved);
  await writeFile(join(root, "text.txt"), "\uFEFFα\r\nold\r\n😀\r\n");
  await run("edit", { path: "text.txt", edits: [{ oldText: "old", newText: "$& new" }] });
  assert.equal(await readFile(join(root, "text.txt"), "utf8"), "\uFEFFα\r\n$& new\r\n😀\r\n");
});
