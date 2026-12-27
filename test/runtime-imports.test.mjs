import assert from "node:assert/strict";
import test from "node:test";
import { DOLLY_ERRNO as E } from "../page/process-constants.mjs";
import { browser, worker } from "../host/runtime/runtime.mjs";

test("the runtime's imports take bytes of the kernel's memory alone, each at most its own limit", t => {
  // Node has no shared 64-bit memory: the module gets one of 32-bit addresses.
  const pages = 40, end = pages * 65536, Memory = WebAssembly.Memory, sent = [];
  WebAssembly.Memory = function () { return new Memory({ initial: pages, maximum: pages, shared: true }); };
  t.after(() => { WebAssembly.Memory = Memory; });
  t.mock.method(globalThis, "fetch", async () => { throw new Error("no process files here"); });
  const runtime = worker({ send: message => sent.push(message), runtimeBase: "https://page.example/", configuration: {} });
  t.after(() => runtime.dispose());
  sent.length = 0;
  runtime.setBuildInputs([new Blob(["build input"])]);
  const { "env.dolly_entropy": entropy, "env.dolly_bootstrap_write_bytes": write, "env.dolly_build_input_read": read } = runtime.bindings;
  const outside = [[-1n, 1n], [BigInt(end), 1n], [BigInt(end - 1), 2n], [2n ** 62n, 1n], [8n, -1n]];
  for (const [take, most] of [[entropy, 65536], [write, 1024 * 1024], [(at, size) => read(0, 0n, at, size), 11]]) {
    for (const [at, size] of [...outside, [8n, BigInt(most + 1)]]) assert.equal(take(at, size), -E.EINVAL, `${at} ${size}`);
  }
  for (const [input, offset] of [[1, 0n], [-1, 0n], [0, -1n], [0, 11n], [0, 2n ** 62n]]) assert.equal(read(input, offset, 8n, 1n), -E.EINVAL, `${input} ${offset}`);
  assert.deepEqual(sent, []);
  assert.equal(entropy(8n, 65536n), 0);
  assert.equal(write(8n, 1048576n), 0);
  assert.equal(sent[0].bytes.length, 1048576);
});

test("the page starts a process's Worker from a blob: URL alone", t => {
  const started = [];
  globalThis.Worker = class { constructor(url) { started.push(url); } postMessage() {} terminate() {} };
  t.after(() => { delete globalThis.Worker; });
  const start = browser({ ask() {}, send() {} }).messages["worker-start"];
  for (const url of ["https://page.example/a.js", "data:text/javascript,1", "javascript:1"]) assert.throws(() => start({ id: 1, url }), /blob: URL/);
  start({ id: 1, url: "blob:https://page.example/1" });
  assert.deepEqual(started, ["blob:https://page.example/1"]);
});
