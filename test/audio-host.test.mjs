import assert from "node:assert/strict";
import test from "node:test";
import { worker } from "../host/audio/audio.mjs";
import { DOLLY_ERRNO as E } from "../page/process-constants.mjs";
import { createLeaseBridge } from "../host/runtime/lease-bridge.mjs";
import { createAudioProvider } from "../host/audio/provider.mjs";
import { audioRing } from "../host/audio/ring.mjs";

const rings = () => Array.from({ length: 4 }, () => audioRing().buffer);

test("audio module answers writes and questions in the call, and frees a slot once the page let go of its stream", () => {
  const memory = new WebAssembly.Memory({ initial: 1, maximum: 2, shared: true });
  const mailbox = 64, address = 1024, sent = [];
  let serviced = 0, sequence = 0;
  const module = worker({ send: message => sent.push(message), configuration: { rings: rings() },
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
  // OPEN waits for the page to connect the stream: where it cannot, the program has no device and the slot is free.
  const opened = (error = 0) => module.messages["audio-opened"]({ scope: sent.at(-1).scope, sequence: sent.at(-1).sequence, bytes: sent.at(-1).bytes, error });
  assert.equal(request(1, 1), 0);
  assert.deepEqual([reply()[0], sent.length, sent[0].type, sent[0].scope], [0, 1, "audio-open", 1]);
  opened(E.ENODEV);
  assert.deepEqual(reply(), [1, 1, sequence, E.ENODEV, 0]);
  assert.equal(request(1, 5), 0);
  opened();
  assert.deepEqual(reply(), [1, 5, sequence, 0, 16]);
  memory.grow(1);
  // STATUS is answered when the call returns, with nothing left to service.
  serviced = 0;
  assert.equal(request(3, 5), 0);
  assert.deepEqual(reply(), [1, 5, sequence, 0, 16]);
  assert.equal(serviced, 0);
  // An ended stream holds its slot until the page let go of it, however often it is revoked.
  assert.equal(dispatch(0n, 5n), 0);
  assert.equal(dispatch(0n, 5n), 0);
  assert.deepEqual(sent.slice(2), [{ type: "audio-close", scope: 5, revoked: true }]);
  assert.equal(request(1, 9), -E.EBUSY);
  module.messages["audio-closed"]({ scope: 5, revoked: true });
  assert.equal(serviced, 1);
  assert.equal(request(1, 9), 0);
  opened();
  // CLOSE waits for the page; one still waiting when the module goes is answered ENOSYS.
  Atomics.store(new Int32Array(memory.buffer, mailbox, 1), 0, 0);
  assert.equal(request(4, 9), 0);
  assert.deepEqual([reply()[0], sent.at(-1).type], [0, "audio-close"]);
  module.messages["audio-closed"]({ scope: 9, sequence: sequence - 1 });
  assert.equal(reply()[0], 0, "a stale answer must not complete a request");
  module.dispose();
  assert.deepEqual(reply(), [1, 9, sequence, E.ENOSYS, 0]);
  assert.equal(dispatch(BigInt(address), 32n), -E.ENOSYS);
});

test("a slot's next stream plays from its own first sample, whatever of the last one the audio thread had left", async () => {
  // The audio thread's own code, a quantum of 128 frames at a time.
  let Processor;
  globalThis.AudioWorkletProcessor = class {};
  globalThis.registerProcessor = (name, processor) => { Processor = processor; };
  await import("../host/audio/worklet.mjs");
  const slots = rings(), provider = createAudioProvider({ rings: slots }), thread = new Processor({ processorOptions: { ring: slots[0] } });
  let sequence = 0;
  function ask(operation, scope, sample) {
    const body = new Uint8Array(sample === undefined ? 0 : 8 + 256 * 8), view = new DataView(body.buffer);
    if (body.length) { view.setUint32(0, 256, true); for (let at = 8; at < body.length; at += 4) view.setFloat32(at, sample, true); }
    const { bytes, error } = provider.dispatch({ operation, scope, sequence: ++sequence, body });
    assert.equal(error, 0);
    return new DataView(bytes.buffer);
  }
  const [OPEN, WRITE, STATUS, CLOSE] = [1, 2, 3, 4];
  const played = scope => { const view = ask(STATUS, scope); return [view.getUint32(0, true), Number(view.getBigUint64(8, true))]; };
  function quantum() {
    const channels = [new Float32Array(128), new Float32Array(128)];
    assert.equal(thread.process([], [channels]), true);
    assert.ok(channels.every(channel => channel.every(sample => sample === channels[0][0])));
    return channels[0][0];
  }
  // Closed with a quantum unplayed; the thread runs before the next stream opens, or does not.
  for (const [at, between] of [0, 1, 0, 3].entries()) {
    const scope = 1 + at * 8, next = scope + 4;
    ask(OPEN, scope); ask(WRITE, scope, 0.5);
    assert.deepEqual([quantum(), quantum(), ...played(scope)], [0, 0.5, 128, 128]);
    ask(CLOSE, scope);
    for (let i = 0; i < between; ++i) assert.equal(quantum(), 0);
    ask(OPEN, next);
    assert.deepEqual(played(next), [0, 0]);
    ask(WRITE, next, 0.25);
    assert.deepEqual(played(next), [256, 0]);
    assert.deepEqual([quantum(), quantum(), quantum(), quantum(), ...played(next)], [0, 0.25, 0.25, 0, 0, 256]);
    ask(CLOSE, next);
  }
  // A suspended context: no quantum between any number of streams.
  for (let scope = 33; scope < 433; scope += 4) { ask(OPEN, scope); ask(WRITE, scope, 0.5); assert.deepEqual(played(scope), [256, 0]); ask(CLOSE, scope); }
  ask(OPEN, 433); ask(WRITE, 433, 0.25);
  assert.deepEqual([quantum(), quantum(), ...played(433)], [0, 0.25, 128, 128]);
});
