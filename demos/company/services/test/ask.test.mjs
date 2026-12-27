// The skills' own commands, run as they are written against the stand-ins, and what `ask` does with
// text that is not meant well.
// Needs curl, jq and a POSIX shell (ASK_SHELL, default sh): node --test demos/company/services/test/ask.test.mjs
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { mkdir, mkdtemp, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after, before, test } from "node:test";
import { commands, configuration, files, services, skills, standIns } from "./stand-ins.mjs";

const shell = process.env.ASK_SHELL ?? "sh";
let home, corp;
before(async () => {
  corp = await standIns({ jira: { "GET empty": () => [204, ""], "GET line": () => [200, "\n"] } });
  home = await mkdtemp(join(tmpdir(), "ask-"));
  await mkdir(join(home, ".config/services"), { recursive: true });
  await mkdir(join(home, "bin"));
  await writeFile(join(home, "bin/ask"), `#!/bin/sh\nexec ${shell} ${join(skills, "services/ask")} "$@"\n`, { mode: 0o755 });
  for (const name in services) await writeFile(join(home, ".config/services", name), configuration(corp.origin, name));
  for (const name in files) await writeFile(join(home, name), files[name]);
});
after(async () => {
  corp.server.close();
  await rm(home, { recursive: true });
});

// Not spawnSync: the stand-ins answer from this process.
const run = (command, ...values) => new Promise(done => {
  const child = spawn(shell, ["-c", command, "sh", ...values], { cwd: home, env: { ...process.env, HOME: home, PATH: `${home}/bin:${process.env.PATH}` }, stdio: ["ignore", "pipe", "pipe"] });
  let out = "", errors = "";
  child.stdout.setEncoding("utf8").on("data", part => { out += part; });
  child.stderr.setEncoding("utf8").on("data", part => { errors += part; });
  child.on("close", status => done({ status, out, errors, received: corp.received() }));
});

// These answer nothing when they succeed.
const silent = ["POST issue/ORD-142/transitions", "POST "];
for (const name in services) {
  test(`${name}: every command the skill shows does what it says`, async () => {
    const asked = new Set();
    for (const command of await commands(name)) {
      const { status, out, errors, received } = await run(command);
      assert.deepEqual([status, errors, received.length], [0, "", 1], command);
      if (!silent.includes(received[0].asked)) assert.match(out, /\S/, command);
      assert.doesNotMatch(out, /\bnull\b|\u001b/, command);
      asked.add(received[0].asked);
    }
    assert.deepEqual([...asked].sort(), Object.keys(services[name].routes).sort(), "the stand-in answers what the skill asks, and no more");
  });
}

test("a text arrives as it was written, whatever is in it", async () => {
  const text = "@ada `id` $(id) \"a\" 'b' \\n & = ? # % ü 日本\nsecond";
  const post = await run('ask slack POST chat.postMessage channel=C1 text="$1"', text);
  assert.deepEqual([post.status, post.received[0].body], [0, { channel: "C1", text }]);
  const search = await run('ask jira search/jql jql="$1" fields=summary', `project = ORD AND ${text}`);
  assert.deepEqual(search.received[0].query, { jql: `project = ORD AND ${text}`, fields: "summary" });
  const file = await run("ask slack POST chat.postMessage channel=C1 text@=message.txt");
  assert.equal(file.received[0].body.text, files["message.txt"]);
});

test("a refusal is a failure, on standard error, with the service's own words", async () => {
  for (const [command, words] of [
    ["ask github repos/acme/secret", /answered 404[^]*Not Found/],
    ["ask jira search/jql jql=x fields=summary", /answered 400[^]*unbounded/],
    ["ask slack conversations.history channel=C9", /refused[^]*not_in_channel/],
  ]) {
    const { status, out, errors } = await run(command);
    assert.deepEqual([status, out], [22, ""], command);
    assert.match(errors, words);
  }
});

test("nothing is sent when the command is wrong", async () => {
  for (const command of ["ask", "ask nosuch x", "ask jira issue/ORD-1 fields", "ask slack POST chat.postMessage text@=no-such-file", "ask jira POST x transition:='{'"]) {
    const { status, errors, received } = await run(command);
    assert.deepEqual([status, received], [2, []], `${command}: ${errors}`);
  }
});

test("an answer without a body, or with an empty line, is a success", async () => {
  for (const path of ["empty", "line"]) {
    const { status, errors } = await run(`ask jira ${path}`);
    assert.deepEqual([status, errors], [0, ""], path);
  }
});
