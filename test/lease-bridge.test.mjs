import assert from "node:assert/strict";
import test from "node:test";
import { createLeaseBridge } from "../host/runtime/lease-bridge.mjs";
import { DOLLY_ERRNO as E } from "../page/process-constants.mjs";

const OPEN = 1, CLOSE = 2, READ = 3, slots = 2, packetBytes = 64, replyBytes = 64, stride = 64 + replyBytes, mailbox = 64, address = 4096;
function fixture(at = mailbox) {
  const memory = new WebAssembly.Memory({ initial: 1, maximum: 1, shared: true }), sent = [];
  const bridge = createLeaseBridge({ type: "device", version: 0, slots, packetBytes, replyBytes, open: OPEN, close: CLOSE }, memory, at,
    message => sent.push(message), () => {});
  const ask = (operation, scope, sequence, fields = {}, size = 32) => {
    const view = new DataView(memory.buffer, address, 64);
    for (let word = 0; word < 16; word++) view.setUint32(word * 4, 0, true);
    for (const [offset, value] of [[4, operation], [8, scope], [16, sequence], [24, size - 32], ...Object.entries(fields)]) view.setUint32(offset, value, true);
    return bridge.dispatch({ address: BigInt(address), bytes: BigInt(size) });
  };
  const answer = (scope, sequence, bytes = new Uint8Array(), error = 0) => bridge.acknowledge({ scope, sequence, error, bytes });
  return { memory, sent, bridge, ask, answer };
}

test("a leased device's mailbox and packets lie in Wasm memory", () => {
  for (const at of [0, -4, 66, NaN, 65536 - slots * stride + 4, 2 ** 53]) assert.throws(() => fixture(at), /Invalid device mailbox/, String(at));
  const { bridge, sent, ask } = fixture();
  for (const [at, bytes] of [[-1n, 32n], [65505n, 32n], [65536n, 32n], [2n ** 62n, 32n], [4096n, 0n], [4096n, -1n], [4096n, 31n], [4096n, 65n],
    [4096n, 2n ** 62n], [0n, 2n ** 32n]]) assert.equal(bridge.dispatch({ address: at, bytes }), -E.EINVAL, `${at} ${bytes}`);
  for (const offset of [0, 12, 20, 28]) assert.equal(ask(OPEN, 1, 1, { [offset]: 1 }), -E.EINVAL, `header field ${offset}`);
  for (const size of [0, 1]) assert.equal(ask(OPEN, 1, 1, { 24: 8 + size }, 40), size ? -E.EINVAL : 0);
  assert.equal(sent.length, 1);
});

test("one live scope holds a slot, one request of it is out at a time, and no sequence comes twice", () => {
  const { ask, answer, sent, bridge, memory } = fixture();
  assert.equal(ask(READ, 1, 1), -E.EBADF, "before OPEN");
  assert.equal(ask(OPEN, 1, 1), 0);
  assert.equal(ask(READ, 1, 2), -E.EBUSY, "while OPEN is out");
  answer(3, 1);
  assert.equal(ask(READ, 1, 2), -E.EBUSY, "another scope's answer ended it");
  answer(1, 1);
  assert.equal(ask(OPEN, 1, 2), -E.EBUSY);
  assert.equal(ask(READ, 3, 2), -E.EBUSY, "another scope of the slot");
  assert.equal(ask(READ, 1, 1), -E.ESTALE);
  assert.equal(ask(READ, 1, 2), 0);
  // A reply longer than its slot is an error, not the next slot's bytes.
  answer(1, 2, new Uint8Array(replyBytes + 1).fill(255));
  const words = new Int32Array(memory.buffer, mailbox, 5), next = new Uint8Array(memory.buffer, mailbox + stride, stride);
  assert.deepEqual([words[3], words[4]], [E.EIO, 0]);
  assert.ok(next.every(byte => byte === 0));
  // Revoked, it takes no request until the page has let go, and no other scope takes its place.
  const before = sent.length;
  for (const scope of [3n, 1n, 1n]) assert.equal(bridge.dispatch({ address: 0n, bytes: scope }), 0);
  assert.deepEqual(sent.slice(before), [{ type: "device-revoke", scope: 1 }]);
  for (const scope of [1, 3]) assert.equal(ask(OPEN, scope, 3), -E.EBUSY);
  bridge.acknowledge({ scope: 1, revoked: true });
  assert.equal(ask(OPEN, 3, 1), 0);
});
