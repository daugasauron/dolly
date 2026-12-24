import assert from "node:assert/strict";
import * as net from "node:net";
import test from "node:test";
import util from "node:util";
import vm from "node:vm";
import { janisContext } from "./fixtures/janis-context.mjs";

test("Janis IP classification matches Node for literals, compression, mapped addresses and invalid input", () => {
  const actual = janisContext().__janisBuiltin("net");
  const cases = [undefined, null, 123, {}, ["127.0.0.1"], "", "localhost", "127.1", "127.0.0.1",
    "0.0.0.0", "255.255.255.255", "256.0.0.1", "01.2.3.4", "1.2.3.4/24", "127.0.0.1\n",
    "::", "::1", "[::1]", "::1\n", "1::2::3", "1:2:3:4:5:6:192.0.2.1", "::ffff:192.0.2.1",
    "::ffff:192.000.2.1", "fe80::1%eth0", "fe80::1%eth_0", "fe80::1%", "fe80::1%eth0:2"];
  for (let start = 0; start < 8; start++) for (let count = 1; count <= 8 - start; count++) {
    const parts = ["2001", "db8", "0", "a", "12", "ffff", "9", "1"];
    const address = parts.slice(0, start).join(":") + "::" + parts.slice(start + count).join(":");
    for (const suffix of ["", "%en0", "%a-b.c:2", "%bad_zone", ":", "::", "/64"])
      cases.push(address + suffix);
    cases.push(address.replace("::", ":::"), address.replace("::", "::gggg:"));
  }
  for (const value of cases) for (const name of ["isIP", "isIPv4", "isIPv6"])
    assert.equal(actual[name](value), net[name](value), `${name}(${JSON.stringify(value)})`);
});

test("Janis's assert and assert/strict pass and fail where Node's do", async () => {
  const context = janisContext(), loose = context.__janisBuiltin("assert"), strict = context.__janisBuiltin("assert/strict");
  const nodeLoose = (await import("node:assert")).default;
  class Wrong extends Error {}
  const thrower = () => { throw new Wrong("bad input"); };
  const cases = [["ok", 0], ["ok", 1], ["equal", 1, "1"], ["notEqual", 1, 2], ["strictEqual", NaN, NaN],
    ["notStrictEqual", 1, 1], ["deepEqual", { a: [1, 2] }, { a: [1, 2] }], ["deepEqual", { a: 1 }, { a: "1" }],
    ["deepStrictEqual", { a: 1 }, { a: "1" }], ["deepStrictEqual", new Map([[1, { b: 2 }]]), new Map([[1, { b: 2 }]])],
    ["deepStrictEqual", new Set([1, 2]), new Set([2, 1])], ["deepStrictEqual", new Map([[{ k: 1 }, new Set([1, 2])]]), new Map([[{ k: 1 }, new Set([2, 1])]])], ["deepStrictEqual", [1, 2], [1, 2, 3]],
    ["deepStrictEqual", new Date(5), new Date(5)], ["deepStrictEqual", Buffer.from("ab"), Buffer.from("ac")],
    ["notDeepStrictEqual", [1], ["1"]], ["match", "abc", /b/], ["doesNotMatch", "abc", /b/],
    ["throws", thrower], ["throws", thrower, Wrong], ["throws", thrower, RangeError], ["throws", thrower, /bad/],
    ["throws", thrower, { message: "bad input" }], ["throws", thrower, { message: /input$/ }], ["throws", () => {}],
    ["doesNotThrow", thrower], ["doesNotThrow", () => {}], ["fail"], ["ifError", null], ["ifError", new Error("x")]];
  const outcome = (run, args) => { try { run(...args); return "passed"; } catch (error) { return error.code ?? error.name; } };
  for (const [assertions, node] of [[loose, nodeLoose], [strict, assert]]) for (const [name, ...args] of cases)
    assert.equal(outcome(assertions[name], args), outcome(node[name], args), `${name}(${args.map(String).join(", ")})`);
  await strict.rejects(Promise.reject(new Wrong("x")), Wrong);
  await strict.rejects(strict.rejects(Promise.resolve()), { code: "ERR_ASSERTION" });
  await strict.doesNotReject(async () => {});
});

test("readline/promises answers question with a promise", async () => {
  const { __janisBuiltin } = janisContext(), events = __janisBuiltin("events");
  const input = Object.assign(new events.EventEmitter(), { resume() {}, pause() {} });
  const written = [], lines = __janisBuiltin("readline/promises").createInterface({ input, output: { write: text => written.push(text) } });
  const answer = lines.question("name? ");
  input.emit("data", "Kyoto\n");
  assert.equal(await answer, "Kyoto");
  assert.deepEqual(written, ["name? "]);
  lines.close();
});

test("enabling the compile cache reports that Janis has none", () => {
  const module = janisContext().__janisBuiltin("module");
  assert.equal(module.enableCompileCache().status, module.constants.compileCacheStatus.FAILED);
});

test("unsupported readline terminal operations fail explicitly", () => {
  const readline = janisContext().__janisBuiltin("readline");
  for (const name of ["emitKeypressEvents", "clearLine", "cursorTo", "moveCursor"])
    assert.throws(() => readline[name](), { code: "ENOSYS" });
});

test("chmod reaches the substrate with a numeric mode", async () => {
  const calls = [];
  const fs = janisContext({ fsChmod: (path, mode) => { calls.push([path, mode]); } }).__janisBuiltin("fs");
  fs.chmodSync("/workspace/file", 0o755);
  await fs.promises.chmod("/workspace/file", "644");
  assert.deepEqual(calls, [["/workspace/file", 0o755], ["/workspace/file", 0o644]]);
});

test("raw mode reaches the terminal, so Ctrl+C becomes input, only for a TTY stdin", () => {
  const calls = [];
  for (const tty of [false, true]) {
    const { process } = janisContext({ isatty: () => tty, setRawMode: raw => calls.push(raw) });
    assert.equal(process.stdin.setRawMode(true).isRaw, true);
    assert.equal(process.stdin.setRawMode(false).isRaw, false);
  }
  assert.deepEqual(calls, [true, false]);
});

test("worker_threads describes the one thread and Worker construction fails explicitly", () => {
  const workers = janisContext().__janisBuiltin("worker_threads");
  assert.deepEqual([workers.isMainThread, workers.threadId], [true, 0]);
  assert.throws(() => new workers.Worker("/workspace/worker.js"), { code: "ENOSYS" });
});

test("zlib classes exist for subclassing and fail when constructed", () => {
  const zlib = janisContext().__janisBuiltin("zlib");
  for (const name of ["Inflate", "Deflate", "Gunzip"]) {
    assert.equal(typeof zlib[name].prototype, "object");
    assert.throws(() => new zlib[name](), { code: "ERR_METHOD_NOT_IMPLEMENTED" });
  }
});

test("unsupported host resource queries fail explicitly", async () => {
  const janis = janisContext();
  const os = janis.__janisBuiltin("os");
  assert.equal(os.cpus().length, 0);
  for (const name of ["totalmem", "freemem"]) assert.throws(() => os[name](), { code: "ENOSYS" });
  assert.throws(() => janis.process.memoryUsage(), { code: "ENOSYS" });
  await assert.rejects(janis.fetch("https://example.test/", { redirect: "manual" }), { name: "TypeError" });
});

test("util.inspect names functions by kind and format prints undefined, as in Node", () => {
  const janis = janisContext();
  const { inspect, format } = janis.__janisBuiltin("util");
  const functions = vm.runInContext("[function named() {}, () => {}, async function load() {}, async () => {}, " +
    "function* walk() {}, async function* stream() {}, class Point {}, class {}, Math.max]", janis);
  for (const value of functions) assert.equal(inspect(value), util.inspect(value));
  assert.equal(format(undefined), util.format(undefined));
  assert.equal(format("%s", undefined), util.format("%s", undefined));
});
