import assert from "node:assert/strict";
import test from "node:test";
import { worker } from "../host/audio/audio.mjs";
import { DOLLY_ERRNO as E } from "../page/process-constants.mjs";
import { createLeaseBridge } from "../host/runtime/lease-bridge.mjs";

test("audio module answers in the call, and frees a slot once the page let go of its stream", () => {
  const memory = new WebAssembly.Memory({ initial: 1, maximum: 2, shared: true });
  const mailbox = 64, address = 1024, sent = [];
  let serviced = 0, sequence = 0;
  const module = worker({ send: message => sent.push(message), configuration: { playable: true },
    get: name => { assert.equal(name, "runtime");
      return { leaseBridge: (lease, address, send) => createLeaseBridge(lease, memory, address, send, () => ++serviced) }; } });
  const dispatch = module.bindings["env.dolly_audio_dispatch"];
  assert.equal(dispatch(BigInt(address), 32n), -E.ENOSYS);
  module.start({ kernel: { dolly_audio_mailbox_address: () => BigInt(mailbox) } });
  const view = () => new DataView(memory.buffer, address, 32);
  function request(operation, scope) {
    new Uint8Array(memory.buffer, address, 32).fill(0);
    view().setUint32(4, operation, true); view().setUint32(8, scope, true); view().setUint32(16, ++sequence, true);
    return dispatch(BigInt(address), 32n);
  }
  const reply = () => [...new Int32Array(memory.buffer, mailbox, 5)];
  // The whole header is checked here: version, body length and the reserved words.
  request(3, 1);
  for (const [offset, value] of [[0, 1], [12, 1], [20, 1], [24, 4], [28, 1]]) {
    view().setUint32(4, 1, true);
    view().setUint32(offset, value, true);
    assert.equal(dispatch(BigInt(address), 32n), -E.EINVAL, `a header altered at ${offset}`);
    view().setUint32(offset, 0, true);
  }
  // OPEN and STATUS are answered when the call returns, with nothing left to service; the page is told of the stream.
  assert.equal(request(1, 1), 0);
  assert.deepEqual(reply(), [1, 1, sequence, 0, 16]);
  assert.deepEqual([sent.length, sent[0].type, sent[0].scope], [1, "audio-open", 1]);
  memory.grow(1);
  assert.equal(request(3, 1), 0);
  assert.deepEqual(reply(), [1, 1, sequence, 0, 16]);
  assert.equal(serviced, 0);
  // An ended stream holds its slot until the page let go of it, however often it is revoked.
  assert.equal(dispatch(0n, 1n), 0);
  assert.equal(dispatch(0n, 1n), 0);
  assert.deepEqual(sent.slice(1), [{ type: "audio-close", scope: 1, revoked: true }]);
  assert.equal(request(1, 5), -E.EBUSY);
  module.messages["audio-closed"]({ scope: 1, revoked: true });
  assert.equal(serviced, 1);
  assert.equal(request(1, 5), 0);
  // CLOSE waits for the page; one still waiting when the module goes is answered ENOSYS.
  Atomics.store(new Int32Array(memory.buffer, mailbox, 1), 0, 0);
  assert.equal(request(4, 5), 0);
  assert.deepEqual([reply()[0], sent.at(-1).type], [0, "audio-close"]);
  module.messages["audio-closed"]({ scope: 5, sequence: sequence - 1 });
  assert.equal(reply()[0], 0, "a stale answer must not complete a request");
  module.dispose();
  assert.deepEqual(reply(), [1, 5, sequence, E.ENOSYS, 0]);
  assert.equal(dispatch(BigInt(address), 32n), -E.ENOSYS);
});
