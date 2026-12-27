import assert from "node:assert/strict";
import test from "node:test";
import { controlBytes, controlWord } from "../page/process-control.mjs";

// Run the actual Worker as an ES module with a local supervisor, two successful handoffs
// to the same Worker, then cancellation while it is waiting for the third memory.
test("a thread leaves no cancellation waiter when its Worker parks", { timeout: 5000 }, async () => {
  // (module (func (export "_start")))
  const module = new WebAssembly.Module(Uint8Array.of(
    0, 97, 115, 109, 1, 0, 0, 0, 1, 4, 1, 96, 0, 0, 3, 2, 1, 0,
    7, 10, 1, 6, 95, 115, 116, 97, 114, 116, 0, 0, 10, 4, 1, 2, 0, 11,
  ));
  const memory = new WebAssembly.Memory({ initial: 1, maximum: 1, shared: true });
  const replies = [], starts = [], ports = [];
  const supervisor = new EventTarget();
  function send(tid) {
    const control = new SharedArrayBuffer(controlBytes);
    const words = new Int32Array(control);
    const received = new Int32Array(new SharedArrayBuffer(4));
    const { port1, port2 } = new MessageChannel();
    ports.push(port1, port2);
    starts.push({ words, received });
    const next = { processors: 8, pid: 1, tid, argument: 0n, mailbox: 1, control, port: port1 };
    const data = tid === 2 ? {
      ...next, type: "configure", module, gateModule: module, kernelMemory: memory,
      memory: { initial: 1n, maximum: 1n }, clockOrigin: performance.timeOrigin, local: [],
      threaded: true, threadOperations: { spawn: 1, exit: 2 }, threadEntry: "_start",
    } : { ...next, type: "thread" };
    supervisor.dispatchEvent(new MessageEvent("message", { data }));
    if (tid < 4) port2.postMessage({ memory, received });
    else setImmediate(() => {
      Atomics.store(words, controlWord.start, 2);
      Atomics.notify(words, controlWord.start);
    });
  }
  supervisor.postMessage = reply => {
    replies.push([reply.type, reply.tid]);
    if (reply.type === "thread-finished") queueMicrotask(() => send(reply.tid + 1));
  };
  supervisor.close = () => {};
  const add = supervisor.addEventListener.bind(supervisor);
  supervisor.addEventListener = (type, ...args) => {
    add(type, ...args);
    if (type === "message") {
      supervisor.addEventListener = add;
      queueMicrotask(() => send(2));
    }
  };
  const saved = Object.getOwnPropertyDescriptor(globalThis, "self");
  try {
    globalThis.self = supervisor;
    await import("../page/process-worker.mjs");
    assert.deepEqual(replies, [["thread-finished", 2], ["thread-finished", 3], ["unstarted", 4]]);
    assert.deepEqual(starts.map(s => Atomics.load(s.received, 0)), [1, 1, 0]);
    assert.deepEqual(starts.map(s => Atomics.load(s.words, controlWord.start)), [1, 1, 2]);
    // notify reports how many waiters it woke, independent of timing and GC.
    assert.deepEqual(starts.map(s => Atomics.notify(s.words, controlWord.start)), [0, 0, 0]);
  } finally {
    for (const port of ports) port.close();
    if (saved) Object.defineProperty(globalThis, "self", saved);
    else delete globalThis.self;
  }
});
