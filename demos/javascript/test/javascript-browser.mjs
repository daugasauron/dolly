// The quickjs, janis and typescript packages in a session that installs the
// last: upstream's qjs, Janis's commands, files, processes and HTTP, UTF-8
// streams, and tsc.
// Usage: node demos/javascript/test/javascript-browser.mjs
import assert from "node:assert/strict";
import { mkdtemp, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, installProbe } from "../../browser.mjs";
import { bundled, bundleWithNode, rollup } from "./fixtures/rollup-bundle.mjs";
import { observe } from "./fixtures/node-oracle.mjs";
import { decoderCases } from "./fixtures/utf8-cases.mjs";

const oracleRoot = await mkdtemp(`${tmpdir()}/janis-node-oracle-`);
const oracle = JSON.stringify(await observe(oracleRoot));
await rm(oracleRoot, { recursive: true });

const bundleRoot = await mkdtemp(`${tmpdir()}/janis-rollup-`);
const bundle = bundleWithNode(`${bundleRoot}/tree`);

const aborted = [];
let queuedRequestSent = false;
async function handle(request, response, path, headers) {
  if (path === "/fixture/never-requested") queuedRequestSent = true;
  if (path === "/fixture/bytes") {
    response.writeHead(200, { ...headers, "content-type": "application/octet-stream" });
    request.pipe(response);
  } else if (path.startsWith("/fixture/abort/")) {
    const record = { name: path.split("/").at(-1), finished: false, closed: false };
    aborted.push(record);
    response.writeHead(200, { ...headers, "content-type": "text/plain" });
    if (record.name !== "before") response.write("prefix");
    const timer = setTimeout(() => { record.finished = true; response.end("suffix"); }, 2000);
    response.once("close", () => { record.closed = true; clearTimeout(timer); });
  } else if (path === "/fixture/http-overlap") {
    // Pairs of requests in one group answer only once both have arrived.
    const group = new URL(request.url, "http://fixture").searchParams.get("group");
    const pair = overlapping.get(group) ?? { responses: [], timer: setTimeout(() => {
      overlapping.delete(group);
      for (const waiting of pair.responses) waiting.writeHead(504, headers).end("requests did not overlap");
    }, 3000) };
    overlapping.set(group, pair);
    pair.responses.push(response);
    if (pair.responses.length === 2) {
      clearTimeout(pair.timer);
      overlapping.delete(group);
      for (const waiting of pair.responses) waiting.writeHead(200, headers).end("OVERLAP-OK\n");
    }
  } else if (path === "/fixture/http-redirect") {
    response.writeHead(307, { ...headers, location: "/fixture/http.txt" }).end();
  } else if (path === "/fixture/node-oracle") {
    response.writeHead(200, { ...headers, "content-type": "application/json" }).end(oracle);
  } else if (path === "/fixture/utf8-reference") {
    response.writeHead(200, { ...headers, "content-type": "application/json" });
    response.end(JSON.stringify(decoderCases(TextDecoder)));
  } else if (path === "/fixture/utf8-stream") {
    response.writeHead(200, { ...headers, "content-type": "text/plain; charset=utf-8", "x-content-type-options": "nosniff" });
    response.flushHeaders();
    for (const byte of [...Buffer.from("日本語😀"), 0xe3]) {
      response.write(Buffer.from([byte]));
      await delay(50);
    }
    response.end();
  } else return false;
  return true;
}
const overlapping = new Map();

const fixtures = Object.fromEntries(["janis-files.mjs", "janis-process.mjs", "janis-terminal.mjs", "node-oracle.mjs", "utf8-browser.mjs", "utf8-cases.mjs", "utf8-writer.c"]
  .map(name => [name, `demos/javascript/test/fixtures/${name}`]));
const bundleFixtures = { "rollup.tar": bundle.tree, ...Object.fromEntries(bundle.files.map(path => [path.split("/").at(-1), path])) };
for (const browser of browsers) await demoTest("javascript", { image: "typescript", timeout: 600_000, browser, server: { handle, fixtures: { ...fixtures, ...bundleFixtures } } }, async ({ server, open }) => {
  const { page, submit, run, start, waitText } = await open({ ...await installProbe("curl", "typescript"), policy: { maxRequests: 256,
    rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET", "POST"] }] } });
  const scratch = "/tmp/dolly-javascript-test";
  await run(`mkdir ${scratch} && cd ${scratch} && for name in ${Object.keys(fixtures).join(" ")}; do curl -fsS ${server.origin}/fixture/$name -o $name || exit 1; done`);
  for (const [command, status = 0] of [
    // qjs is upstream's command: the engine, its own modules over Dolly's files, and nothing of Node or Dolly.
    ["test \"$(qjs -e 'console.log(6 * 7, typeof process, typeof require, typeof Dolly)')\" = '42 undefined undefined undefined'"],
    ["echo 'export const answer = 42' > value.mjs && echo \"import { answer } from './value.mjs'; console.log('ESM-' + answer)\" > main.mjs && test \"$(qjs main.mjs)\" = ESM-42"],
    [`qjs --std -e "const file = std.open('cwd.txt', 'w'); file.puts(os.getcwd()[0]); file.close()" && test "$(cat cwd.txt)" = ${scratch}`],
    // Nothing forks here, and upstream's os.exec says so.
    ["qjs --std -e \"try { os.exec(['true']) } catch (error) { std.exit(7) }\"", 7],
    ["qjs -e \"throw new Error('JS-EXPECTED')\"", 1],
    ["janis --version"],
    [`janis -e 'Dolly.httpStart("GET", "${server.origin}/fixture/http.txt", "", null)'`],
    ["janis -e \"Dolly.writeFile('tty.txt', [process.stdin.isTTY, process.stdout.isTTY, process.stderr.isTTY].join(','))\" && grep -q '^true,true,true$' tty.txt"],
    ["janis -e \"Dolly.writeFile('redirect.txt', String(process.stdout.isTTY))\" > discard.txt && grep -q '^false$' redirect.txt"],
    ["test \"$(janis -e \"console.log('JS-' + (6 * 7))\")\" = JS-42"],
    ["echo \"console.log('ARGS-' + scriptArgs.join(':'))\" > args.js && test \"$(janis args.js alpha beta)\" = ARGS-alpha:beta"],
    ["test \"$(janis main.mjs)\" = ESM-42"],
    ["test \"$(echo \"print([1,2,3].map(x => x * 2).join(','))\" | janis -)\" = 2,4,6"],
    ["janis -e \"throw new Error('JS-EXPECTED')\"", 1],
    ["janis --unsupported", 64],
    // A noninteractive Dolly.shell gives stdin readers EOF and enforces its deadline.
    ["janis -e \"const r = Dolly.shell('cat', ''); if (r.status !== 0) throw new Error(String(r.status))\""],
    ["echo 'int main(void) { volatile unsigned long n = 0; for (;;) n++; }' > loop.c && cc -O0 loop.c -o loop"],
    [`janis -e "const r = Dolly.shell('${scratch}/loop', '', 50); if (r.status !== 124) throw new Error('status ' + r.status)"`],
    ["janis -e \"const c = process.getBuiltinModule('node:crypto'); if (c.createHash('sha256').update('abc').digest('hex') !== 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad') process.exit(1)\""],
    ["janis -e \"const h = process.getBuiltinModule('node:http'); const s = new h.Server(); s.on('error', e => process.exit(e.code === 'ENOSYS' ? 0 : 1)); s.listen(1455)\""],
    ["echo 'export const answer: number = 6 * 7;' > answer.ts && tsc --target ES2023 --module ES2022 --outDir ts answer.ts"],
    [`janis -m -e "import { answer } from '${scratch}/ts/answer.js'; if (answer !== 42) throw new Error('bad TypeScript emit')"`],
  ]) await run(command, status);

  // Rollup, whose parser is a WebAssembly module, writes the bytes it writes under Node.
  await run(`mkdir rollup && curl -fsS ${server.origin}/fixture/rollup.tar -o rollup.tar && tar -xf rollup.tar -C rollup && cd rollup`);
  const bundleStarted = performance.now();
  await run(`janis ${rollup}`);
  console.log(`javascript: Rollup bundled in ${((performance.now() - bundleStarted) / 1000).toFixed(2)} s under Janis, ${bundle.seconds.toFixed(2)} s under Node`);
  for (const path of bundled) await run(`curl -fsS ${server.origin}/fixture/${path.split("/").at(-1)} -o expected && cmp expected ${path}`);
  await run(`cd ${scratch}`);

  for (const engine of ["qjs", "janis"]) {
    const loop = start(`${engine} -e 'console.log("LOOP-STARTED"); for (;;) {}'`);
    await waitText(/\nLOOP-STARTED/);
    await page.keyboard.press("Control+c");
    assert.equal(await loop.done, 130, `Ctrl-C did not interrupt a bytecode loop of ${engine}`);
    await run("clear");
  }
  // Upstream's prompt reads the terminal itself: an expression, then end of input.
  const prompt = start("qjs");
  await waitText(/qjs >\s*$/);
  await page.keyboard.type("6 * 7\n");
  await waitText(/\n42\nqjs >\s*$/);
  await page.keyboard.press("Control+d");
  assert.equal(await prompt.done, 0);

  await run("janis -m janis-terminal.mjs");
  await run("mkdir files && echo target > files/target && ln -s target files/link && ln -s absent files/dangling && ln -s keep-dir files/directory-link");
  await run(`janis -m janis-files.mjs ${scratch}/files`);
  await run(`janis -m node-oracle.mjs ${scratch}/oracle ${server.origin}`);
  // Built-in and CommonJS modules imported from ESM leave nothing in /tmp.
  await run("janis -e \"if (require('node:fs').readdirSync('/tmp').some(name => name.startsWith('janis-'))) process.exit(1)\"");
  // The heap is bounded by the process's memory, not near 510 MB.
  await run("janis -e 'const kept = []; for (let i = 0; i < 48; i++) kept.push(new Uint8Array(16 << 20).fill(1))'");
  await run(`timeout 30 janis -m janis-process.mjs ${scratch} ${server.origin}`);
  await delay(100);
  assert.equal(queuedRequestSent, false, "a cancelled queued fetch reached HTTP");
  assert.deepEqual(aborted.map(({ name, finished, closed }) => [name, finished, closed]).sort(),
    [["before", false, true], ["body", false, true], ["cancel", false, true],
      ["child-one", false, true], ["child-two", false, true], ["peer", true, true]].sort(),
    "abort and exit must close only the owner's HTTP connections");
  await run(`cc utf8-writer.c -o writer && janis -m utf8-browser.mjs ${server.origin}`);
  await run("./writer stdin | janis -m utf8-browser.mjs stdin");
  assert.equal(await submit("janis -m -e 'await new Promise(() => {})'"), 1, "a stranded promise must fail, not spin");

  // A program that is late to read gets what was typed meanwhile in one
  // read, not cut inside a key's sequence. With kitty keyboard flags 7, as
  // Pi asks, a key is its text and an escape sequence for its release: 60
  // keys are 660 bytes. (The script joins its cue so that the echoed command
  // does not show it.)
  const late = start("janis -e '" + [
    "process.stdin.setRawMode(true); process.stdout.write(\"\\x1b[>7u\" + [\"TYPE\", \"NOW\"].join(\"-\") + \"\\n\");",
    "for (const until = Date.now() + 3000; Date.now() < until;) {}",
    "const reads = []; process.stdin.on(\"data\", chunk => reads.push(chunk.length)); process.stdin.resume();",
    "setTimeout(() => { process.stdout.write(\"\\x1b[<u\"); process.stdin.setRawMode(false);",
    "console.log(\"READS-\" + reads.join(\"-\") + \"-END\"); process.exit(0); }, 1000);",
  ].join(" ") + "'");
  await waitText(/TYPE-NOW/);
  await page.keyboard.type("x".repeat(60));
  const [, first] = /READS-(\d+)[-\d]*-END/.exec(await waitText(/READS-[-\d]*-END/));
  assert.ok(Number(first) > 256, `the first read took ${first} bytes`);
  assert.equal(await late.done, 0);
  // Raw mode reads Enter as CR, as Node's does: it clears the terminal's ICRNL.
  const enter = start("janis -e '" + [
    "process.stdin.setRawMode(true); process.stdout.write([\"ENTER\", \"NOW\"].join(\"-\") + \"\\n\");",
    "process.stdin.once(\"data\", chunk => { process.stdin.setRawMode(false); process.exit(chunk[0] === 13 ? 0 : 1); }); process.stdin.resume();",
  ].join(" ") + "'");
  await waitText(/ENTER-NOW/);
  await page.keyboard.press("Enter");
  assert.equal(await enter.done, 0);
  await run(`cd /workspace && rm -rf ${scratch}`);
});
await rm(bundleRoot, { recursive: true });
