import assert from "node:assert/strict";
import test from "node:test";
import * as A from "../host/gpu/abi.mjs";

// The GPU Worker itself (host/gpu/worker.mjs) with a device that takes everything: what is refused
// here is refused by the Worker's own checks of a packet, not by the browser's WebGPU behind them.
// These are the checks WebGPU cannot make for it: whose handle, which scope, how much memory.
const E = A.DOLLY_ERRNO, made = [], listeners = [];
let work = Promise.resolve(); // What the device's queue has still to do.
const resource = (type, fields = {}) => ({ type, ...fields, destroyed: false, destroy() { this.destroyed = true; }, createView: () => ({}),
  async mapAsync() {}, unmap() {}, getMappedRange: (offset = 0, size = fields.size) => new ArrayBuffer(size), getBindGroupLayout: () => ({}),
  getCompilationInfo: async () => ({ messages: [] }) });
const pass = () => new Proxy({}, { get: () => () => {} });
const device = new Proxy({ features: new Set(), lost: new Promise(() => {}), limits: new Proxy({}, { get: () => 2 ** 31 }),
  pushErrorScope() {}, popErrorScope: async () => null,
  queue: { submit() {}, writeBuffer() {}, writeTexture() {}, onSubmittedWorkDone: () => work },
  createCommandEncoder: () => ({ beginRenderPass: pass, beginComputePass: pass, copyTextureToBuffer() {}, copyTextureToTexture() {}, clearBuffer() {}, finish: () => ({}) }) }, {
  get: (target, name) => name in target || !String(name).startsWith("create") ? target[name] : descriptor => {
    const value = resource(name.slice(6), { size: descriptor.size, usage: descriptor.usage, width: descriptor.size?.[0], height: descriptor.size?.[1] });
    made.push(value);
    return value;
  } });
Object.defineProperty(globalThis, "navigator", { configurable: true, value: { gpu: { getPreferredCanvasFormat: () => "bgra8unorm",
  requestAdapter: async () => ({ features: new Set(), limits: {}, info: {}, requestDevice: async () => device }) } } });
Object.assign(globalThis, { self: { addEventListener: (type, listener) => listeners.push(listener) }, postMessage() {},
  GPUTextureUsage: { RENDER_ATTACHMENT: 16, COPY_SRC: 1, COPY_DST: 2, STORAGE_BINDING: 8 }, GPUBufferUsage: { MAP_READ: 1, COPY_DST: 8 }, GPUMapMode: { READ: 1 } });
await import("../host/gpu/worker.mjs");

const S = A.DOLLY_GPU_SLOTS, mailbox = 64, slotBytes = 64 + A.DOLLY_GPU_REPLY_BYTES, address = mailbox + S * slotBytes; // A packet's, behind the slots.
const pages = Math.ceil((address + 2 * A.DOLLY_GPU_PACKET_BYTES) / 65536), memory = new WebAssembly.Memory({ initial: pages, maximum: pages, shared: true });
const control = new Int32Array(new SharedArrayBuffer(32)), asked = new BigInt64Array(control.buffer);
const canvas = { width: 0, height: 0, getContext: () => ({ configure() {}, getCurrentTexture: () => ({}) }) };
const port = { postMessage() {} };
listeners[0]({ data: { port, canvas } });
const configure = at => port.onmessage({ data: { type: "configure", memory, mailbox: at, control: control.buffer } });

// Bytes of OP with 32-bit and 64-bit fields at their places.
function bytesOf(op, size, u32 = {}, u64 = {}) {
  const bytes = new Uint8Array(size), view = new DataView(bytes.buffer);
  view.setUint32(0, op, true); view.setUint32(4, size, true);
  for (const [at, value] of Object.entries(u32)) view.setUint32(at, value, true);
  for (const [at, value] of Object.entries(u64)) view.setBigUint64(at, BigInt(value), true);
  return bytes;
}
let sequence = 0;
function packet(op, scope, body = new Uint8Array(), at = {}) {
  const bytes = new Uint8Array(32 + body.length), view = new DataView(bytes.buffer);
  view.setUint32(4, op, true); view.setBigUint64(8, BigInt(scope), true); view.setBigUint64(16, BigInt(at.sequence ?? ++sequence), true);
  view.setUint32(24, body.length, true);
  bytes.set(body, 32);
  return bytes;
}
const words = (...values) => new Uint8Array(new Uint32Array(values).buffer);
const batch = (scope, ...records) => packet(A.DOLLY_GPU_BATCH, scope, Buffer.concat([words(records.length, 0), ...records]));
const reply = scope => new Int32Array(memory.buffer, mailbox + (scope - 1) % S * slotBytes, 16);
// Rings the doorbell for SIZE bytes at AT: the admission's status, 0 or -errno.
async function ring(at, size) {
  asked[1] = BigInt(at); asked[2] = BigInt(size);
  Atomics.store(control, 0, 1); Atomics.notify(control, 0);
  while (Atomics.load(control, 0)) await new Promise(resolve => setImmediate(resolve));
  return Math.abs(Atomics.load(control, 1));
}
// Sends BYTES: the errno of its admission, or else of its reply.
async function send(bytes) {
  const scope = Number(new DataView(bytes.buffer).getBigUint64(8, true)), answer = reply(scope);
  new Uint8Array(memory.buffer, address, bytes.length).set(bytes);
  Atomics.store(answer, 0, 0);
  const refused = await ring(address, bytes.length);
  if (refused) return refused;
  while (!Atomics.load(answer, 0)) await new Promise(resolve => setTimeout(resolve, 1));
  return answer[3];
}
// Sends BYTES while the device's queue stands still: whether the Worker answers before it moves on.
async function answersAtOnce(bytes) {
  let answered = false;
  const sent = send(bytes).then(errno => { answered = true; return errno; });
  for (let turn = 0; turn < 20 && !answered; turn++) await new Promise(resolve => setTimeout(resolve, 1));
  return { answered, sent };
}
function standStill() {
  let go;
  work = new Promise(resolve => { go = resolve; });
  return () => { work = Promise.resolve(); go(); };
}
const open = (scope, width = 0, height = 0, flags = 0) => send(packet(A.DOLLY_GPU_OPEN, scope, words(width, height, flags, 0)));
const buffer = (id, size, usage = 9) => bytesOf(A.DOLLY_GPU_CREATE_BUFFER, 32, { 24: usage }, { 8: id, 16: size });
const clear = (id, size) => bytesOf(A.DOLLY_GPU_CLEAR_BUFFER, 32, {}, { 8: id, 24: size });
const submit = bytesOf(A.DOLLY_GPU_SUBMIT, 8);
const drawn = (width, height) => [bytesOf(A.DOLLY_GPU_BEGIN_VIEW_PASS, 104, { 16: 1, 20: width, 24: height }), bytesOf(A.DOLLY_GPU_END_RENDER_PASS, 8), submit];
const release = id => bytesOf(A.DOLLY_GPU_RELEASE, 16, {}, { 8: id });
const map = (id, size) => bytesOf(A.DOLLY_GPU_MAP_READ, 32, {}, { 8: id, 24: size });
const read = (scope, id, offset, size) => {
  const body = new Uint8Array(24), view = new DataView(body.buffer);
  [id, offset, size].forEach((value, i) => view.setBigUint64(i * 8, BigInt(value), true));
  return send(packet(A.DOLLY_GPU_READ, scope, body));
};
const imported = (id, owner, theirs, size) => bytesOf(A.DOLLY_GPU_IMPORT, 32, { 16: theirs, 20: owner }, { 8: id, 24: size });
async function counted(scope) {
  assert.equal(await send(packet(A.DOLLY_GPU_INFO, scope)), 0);
  return Number(new DataView(memory.buffer).getBigUint64(mailbox + (scope - 1) % S * slotBytes + 64 + 72, true));
}

test("the mailbox the kernel names lies in its memory, with room for every slot", () => {
  const last = memory.buffer.byteLength - S * slotBytes;
  for (const at of [0, -64, 63, 65, NaN, last + 64, 2 ** 53]) assert.throws(() => configure(at), /Invalid GPU mailbox/, String(at));
  configure(mailbox);
});

test("a request is a packet of its declared size inside Wasm memory", async () => {
  const end = memory.buffer.byteLength;
  for (const [at, size] of [[-1, 32], [end - 31, 32], [end, 32], [2n ** 62n, 32], [address, 0], [address, 31], [address, -32],
    [address, A.DOLLY_GPU_PACKET_BYTES + 1], [address, 2n ** 62n]]) assert.equal(await ring(at, size), E.EFAULT, `${at} ${size}`);
  const good = packet(A.DOLLY_GPU_OPEN, 1, words(0, 0, 0, 0));
  for (const [field, value] of [[0, 1], [24, 15], [24, 17], [28, 1], [12, 1], [20, 1]]) {
    const bytes = good.slice();
    new DataView(bytes.buffer).setUint32(field, value, true);
    assert.equal(await send(bytes), E.EINVAL, `header field ${field} = ${value}`);
  }
  for (const op of [0, A.DOLLY_GPU_SHOW + 1]) assert.equal(await send(packet(op, 1)), E.ENOTSUP);
  assert.equal(await send(packet(A.DOLLY_GPU_WAIT, 1, new Uint8Array(8))), E.EINVAL, "a WAIT with a body");
});

test("a request goes to its own live scope, once", async () => {
  assert.equal(await send(packet(A.DOLLY_GPU_INFO, 1)), E.ESTALE, "before OPEN");
  assert.equal(await open(1), 0);
  assert.equal(await open(1), E.EBUSY);
  assert.equal(await open(1 + S), E.EBUSY, "another scope of the same slot");
  assert.equal(await send(packet(A.DOLLY_GPU_INFO, 1 + S)), E.ESTALE);
  assert.equal(await send(packet(A.DOLLY_GPU_INFO, 1)), 0);
  assert.equal(await send(packet(A.DOLLY_GPU_INFO, 1, undefined, { sequence })), E.EBUSY, "a repeated sequence");
  assert.equal(await ring(0, 9), 0, "the cancellation of a scope that is not there");
  assert.equal(await send(packet(A.DOLLY_GPU_INFO, 1)), 0);
  assert.equal(await send(packet(A.DOLLY_GPU_CLOSE, 1)), 0);
  assert.equal(await open(1), E.EBUSY, "a scope number used again");
  for (const size of [0, -1, 2 ** 32]) assert.equal(await ring(0, size), E.EINVAL, `the cancellation of ${size}`);
});

test("a batch is framed, and nothing of a batch with a bad record is made", async () => {
  assert.equal(await open(9), 0);
  const good = buffer(1, 16), before = made.length;
  const bad = {
    "a count past the packet": packet(A.DOLLY_GPU_BATCH, 9, Buffer.concat([words(2, 0), good])),
    "a count short of the packet": packet(A.DOLLY_GPU_BATCH, 9, Buffer.concat([words(1, 0), good, good])),
    "an unknown flag": packet(A.DOLLY_GPU_BATCH, 9, Buffer.concat([words(1, 2), good])),
    "a record past the packet": batch(9, good, bytesOf(A.DOLLY_GPU_WRITE_BUFFER, 40, { 4: 48, 24: 32, 28: 4 }, { 8: 1 })),
    "a record of no length": batch(9, good, bytesOf(A.DOLLY_GPU_SUBMIT, 8, { 4: 0 })),
    "a record of odd length": batch(9, good, bytesOf(A.DOLLY_GPU_WRITE_BUFFER, 40, { 4: 36, 24: 32, 28: 4 }, { 8: 1 })),
    "a record of another layout": batch(9, good, bytesOf(A.DOLLY_GPU_RELEASE, 24, {}, { 8: 1 })),
    "an upload that starts in its header": batch(9, good, bytesOf(A.DOLLY_GPU_WRITE_BUFFER, 40, { 24: 8, 28: 4 }, { 8: 1 })),
    "an upload past its record": batch(9, good, bytesOf(A.DOLLY_GPU_WRITE_BUFFER, 40, { 24: 32, 28: 12 }, { 8: 1 })),
    "shader text past its record": batch(9, good, bytesOf(A.DOLLY_GPU_CREATE_SHADER, 32, { 16: 9 }, { 8: 2 })),
    "a size no number holds": batch(9, good, buffer(2, 2n ** 53n)),
  };
  for (const [why, bytes] of Object.entries(bad)) assert.equal(await send(bytes), E.EINVAL, why);
  assert.equal(await send(batch(9, ...Array(A.DOLLY_GPU_MAX_COMMANDS + 1).fill(good))), E.E2BIG);
  assert.equal(await send(batch(9, bytesOf(A.DOLLY_GPU_IMPORT + 1, 8))), E.ENOTSUP);
  assert.equal(made.length, before, "a refused batch made something");
  assert.equal(await send(packet(A.DOLLY_GPU_CLOSE, 9)), 0);
});

test("an object's number names one object: what a scope allocated stays counted until it is let go", async () => {
  assert.equal(await open(17), 0);
  assert.equal(await send(batch(17, buffer(5, 1024))), 0);
  for (const id of [5, 4, 2 ** 32]) assert.equal(await send(batch(17, buffer(id, 1024))), E.ENOSPC, `object ${id}`);
  assert.equal(await counted(17), 1024);
  assert.equal(await send(batch(17, buffer(6, 2 ** 31 + 1))), E.ENOMEM, "past the device's largest buffer");
  assert.equal(await send(batch(17, map(6, 16))), E.EBADF);
  assert.equal(await send(batch(17, release(5), release(5))), E.EBADF);
  assert.equal(await counted(17), 0);
  assert.equal(await send(packet(A.DOLLY_GPU_CLOSE, 17)), 0);
});

test("a buffer of another scope is reached through its live owner alone, and at most as large as it is", async () => {
  const owner = 17 + S;
  assert.equal(await open(owner), 0);
  assert.equal(await open(2), 0);
  assert.equal(await send(batch(owner, buffer(1, 4096))), 0);
  const shared = made.at(-1);
  assert.equal(await send(batch(2, map(1, 16))), E.EBADF, "the owner's number is no number of this scope");
  for (const [why, errno, record] of [["no owner", E.EBADF, imported(1, 0, 1, 16)], ["the slot's scope before", E.EBADF, imported(1, 17, 1, 16)],
    ["an empty slot", E.EBADF, imported(1, 3, 1, 16)], ["no such buffer", E.EBADF, imported(1, owner, 2, 16)],
    ["more than it holds", E.EINVAL, imported(1, owner, 1, 4097)], ["nothing of it", E.EINVAL, imported(1, owner, 1, 0)]]) {
    assert.equal(await send(batch(2, record)), errno, why);
  }
  const most = Array.from({ length: A.DOLLY_GPU_MAX_IMPORTS }, (_, i) => imported(i + 1, owner, 1, 4096));
  assert.equal(await send(batch(2, ...most)), 0);
  assert.equal(await send(batch(2, imported(A.DOLLY_GPU_MAX_IMPORTS + 1, owner, 1, 16))), E.ENOSPC);
  assert.equal(await send(batch(2, release(1))), 0);
  assert.equal(shared.destroyed, false, "one holder let go of what others hold");
  assert.equal(await counted(owner), 4096);
  // Held by the other scope, it outlives its owner; the last holder's end lets it go.
  assert.equal(await send(packet(A.DOLLY_GPU_CLOSE, owner)), 0);
  assert.equal(shared.destroyed, false);
  assert.equal(await counted(2), 4096);
  assert.equal(await send(packet(A.DOLLY_GPU_CLOSE, 2)), 0);
  assert.equal(shared.destroyed, true);
});

test("a readback is of mapped bytes and fits its reply", async () => {
  assert.equal(await open(33), 0);
  const size = A.DOLLY_GPU_REPLY_BYTES * 2;
  assert.equal(await send(batch(33, buffer(1, size))), 0);
  assert.equal(await read(33, 1, 0, 16), E.EINVAL, "not mapped");
  assert.equal(await send(batch(33, map(1, 16 * 1024 * 1024 + 1))), E.E2BIG);
  assert.equal(await send(batch(33, map(1, size))), 0);
  const guard = new Int32Array(memory.buffer, mailbox + 33 * slotBytes, 16);
  guard.fill(0x5a5a5a5a);
  assert.equal(await read(33, 1, 0, A.DOLLY_GPU_REPLY_BYTES + 4), E.EINVAL, "past the reply");
  assert.equal(await read(33, 1, size - 8, 16), E.EINVAL, "past the buffer");
  assert.ok(guard.every(word => word === 0x5a5a5a5a), "the next slot's reply was written over");
  assert.equal(await read(33, 1, size - 16, 16), 0);
  assert.equal(await send(packet(A.DOLLY_GPU_CLOSE, 33)), 0);
});

test("a surface is asked for as one, of at most 4096 * 2304 pixels in any shape", async () => {
  let scope = 41;
  for (const [width, height, flags] of [[4096 * 2304 + 1, 1, 0], [4096, 2305, 0], [1, 0, 0], [0, 1, 0], [64, 64, 1], [0, 0, 2]]) {
    assert.equal(await open(scope, width, height, flags), E.EINVAL, `${width}x${height}, flags ${flags}`);
    scope += S;
  }
  // SHOW is an offscreen surface's; a frame is as large as a surface may be, and a scope without one draws none.
  assert.equal(await open(scope), 0);
  assert.equal(await send(packet(A.DOLLY_GPU_SHOW, scope, words(1, 0))), E.EINVAL);
  assert.equal(await read(scope, 0, 0, 16), E.EINVAL);
  const view = (width, height) => bytesOf(A.DOLLY_GPU_BEGIN_VIEW_PASS, 104, { 16: 1, 20: width, 24: height });
  assert.equal(await send(batch(scope, view(64, 64))), E.EINVAL);
  assert.equal(await send(packet(A.DOLLY_GPU_CLOSE, scope)), 0);
  assert.equal(await open(scope += S, 2304, 4096), 0);
  const before = made.length;
  for (const [width, height] of [[4096, 2305], [2305, 4096], [0, 64]]) assert.equal(await send(batch(scope, view(width, height))), E.EINVAL, `${width}x${height}`);
  assert.equal(made.length, before);
  assert.equal(await send(packet(A.DOLLY_GPU_CLOSE, scope)), 0);
});

test("a frame's readback fits its reply too", async () => {
  assert.equal(await open(4, 0, 0, A.DOLLY_GPU_OPEN_OFFSCREEN), 0);
  assert.equal(await read(4, 0, 0, 16), E.EINVAL, "before a frame");
  assert.equal(await send(batch(4, ...drawn(512, 512))), 0);
  const next = new Int32Array(memory.buffer, mailbox + 4 * slotBytes, 16);
  next.fill(0x5a5a5a5a);
  assert.equal(await read(4, 0, 0, A.DOLLY_GPU_REPLY_BYTES + 4), E.EINVAL, "past the reply");
  assert.ok(next.every(word => word === 0x5a5a5a5a), "the next slot's reply was written over");
  assert.equal(await read(4, 0, 512 * 512 * 4, 4), E.EINVAL, "past the frame");
  assert.equal(await read(4, 0, 0, 16), 0);
  next.fill(0);
  assert.equal(await send(packet(A.DOLLY_GPU_CLOSE, 4)), 0);
});

test("a device that falls behind holds its programs: 64 submissions, three frames, 128 MiB of writes", async () => {
  // 65 of them are the first 64 MiB, and 65 the second.
  const write = new Uint8Array(A.DOLLY_GPU_PACKET_BYTES - 40 - 8 - 32), size = write.length - 32;
  write.set(bytesOf(A.DOLLY_GPU_WRITE_BUFFER, 32, { 4: write.length, 24: 32, 28: size }, { 8: 1 }));
  for (const [what, scope, surface, most, records] of [["submissions", 5, 0, 64, [clear(1, 16), submit]], ["frames", 6, 64, 3, drawn(64, 64)],
    ["writes", 7, 0, 130, [write]]]) {
    assert.equal(await open(scope, surface, surface), 0);
    assert.equal(await send(batch(scope, buffer(1, size))), 0);
    const goOn = standStill();
    let taken = 0, last;
    while ((last = await answersAtOnce(batch(scope, ...records))).answered && taken < 2 * most) {
      assert.equal(await last.sent, 0);
      taken++;
    }
    assert.ok(taken <= most && taken >= most / 2, `${taken} ${what}`);
    new Uint8Array(memory.buffer, address, 32).set(packet(A.DOLLY_GPU_INFO, scope));
    assert.equal(await ring(address, 32), E.EBUSY, `a second request beside the waiting ${what}`);
    goOn();
    assert.equal(await last.sent, 0);
    assert.equal(await send(packet(A.DOLLY_GPU_CLOSE, scope)), 0);
  }
});
