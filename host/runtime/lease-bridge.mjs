import { DOLLY_DEVICE_REPLY_HEADER_BYTES as header, DOLLY_DEVICE_REPLY_PUBLISHED, DOLLY_DEVICE_REPLY_WORD_ERRNO,
  DOLLY_DEVICE_REPLY_WORD_LENGTH, DOLLY_DEVICE_REPLY_WORD_SCOPE, DOLLY_DEVICE_REPLY_WORD_SEQUENCE, DOLLY_DEVICE_REPLY_WORD_STATE,
  DOLLY_ERRNO as E } from "./abi.mjs";

// The Worker side of a device leased per process (kernel/device-lease.c). Each
// packet a process submits (dolly_device_header, runtime.h, then the
// operation's body) is checked whole here and goes to the page as
// `TYPE-request` with its operation, scope, sequence and body; the page's
// `TYPE-complete` is published in the lease's reply slot, a header and
// `replyBytes`. `version`, `open` and `close` are the device's. A device the Worker answers itself
// (audio@0) acknowledges within `send`: the kernel, still in its call, reads the reply on return.
export function createLeaseBridge({ type, version, slots: count, packetBytes, replyBytes, open, close }, memory, mailbox, send, complete) {
  const slots = new Array(count), stride = header + replyBytes;
  let sending = false;
  function ask(message, transfers) {
    sending = true;
    try { send(message, transfers); } finally { sending = false; }
  }
  if (!Number.isSafeInteger(mailbox) || mailbox <= 0 || mailbox % 4 ||
      mailbox > memory.buffer.byteLength - count * stride) throw new Error(`Invalid ${type} mailbox`);
  // The reply to the call a slot's lease waits for; its state is published last.
  function publish(slot, entry, error, bytes) {
    const words = new Int32Array(memory.buffer, mailbox + slot * stride, header / 4);
    new Uint8Array(memory.buffer, mailbox + slot * stride + header, bytes.length).set(bytes);
    Atomics.store(words, DOLLY_DEVICE_REPLY_WORD_SCOPE, entry.scope);
    Atomics.store(words, DOLLY_DEVICE_REPLY_WORD_SEQUENCE, entry.sequence);
    Atomics.store(words, DOLLY_DEVICE_REPLY_WORD_ERRNO, error);
    Atomics.store(words, DOLLY_DEVICE_REPLY_WORD_LENGTH, bytes.length);
    Atomics.store(words, DOLLY_DEVICE_REPLY_WORD_STATE, DOLLY_DEVICE_REPLY_PUBLISHED);
    entry.pending = false;
  }
  function acknowledge(message) {
    const slot = (message.scope - 1) % count, entry = slots[slot];
    if (!entry || entry.scope !== message.scope) return;
    if (message.revoked) slots[slot] = undefined;
    else if (entry.sequence === message.sequence) {
      const valid = message.bytes instanceof Uint8Array && message.bytes.byteLength <= replyBytes &&
        Number.isInteger(message.error) && message.error >= 0 && message.error <= 4095;
      const error = valid ? message.error : E.EIO;
      publish(slot, entry, error, valid && !error ? message.bytes : new Uint8Array());
      if (!entry.released && (entry.operation === close || (entry.operation === open && error))) slots[slot] = undefined;
    }
    if (!sending) complete();
  }
  // The device is going (its module was disabled, or the page ends): the page's
  // answer to a call still waiting will find no one, so the call is answered
  // here as every later one is, ENOSYS. The supervisor's next tick delivers it.
  function dispose() {
    slots.forEach((entry, slot) => { if (entry?.pending) publish(slot, entry, E.ENOSYS, new Uint8Array()); });
  }
  function dispatch({address: addressValue, bytes: sizeValue}) {
    const address = Number(addressValue), size = Number(sizeValue);
    if (!Number.isSafeInteger(address) || !Number.isSafeInteger(size) || address < 0 || size <= 0) return -E.EINVAL;
    if (!address) {
      if (size > 0xffffffff) return -E.EINVAL;
      const entry = slots[(size - 1) % count];
      if (entry?.scope === size && !entry.released) {
        entry.released = true; ask({type: `${type}-revoke`, scope: size});
      }
      return 0;
    }
    if (size < 32 || size > packetBytes || address > memory.buffer.byteLength - size) return -E.EINVAL;
    const packet = new Uint8Array(memory.buffer, address, size).slice();
    const view = new DataView(packet.buffer), scope = view.getUint32(8, true), sequence = view.getUint32(16, true);
    const operation = view.getUint32(4, true);
    if (view.getUint32(0, true) !== version || !scope || !sequence || view.getUint32(12, true) || view.getUint32(20, true) ||
        view.getUint32(24, true) !== size - 32 || view.getUint32(28, true)) return -E.EINVAL;
    const slot = (scope - 1) % count, entry = slots[slot];
    if (entry?.pending || entry?.released) return -E.EBUSY;
    if (entry && operation === open) return -E.EBUSY;
    if (entry && entry.scope !== scope) return -E.EBUSY;
    if (!entry && operation !== open) return -E.EBADF;
    if (entry && sequence <= entry.sequence) return -E.ESTALE;
    slots[slot] = {scope, sequence, operation, pending: true, released: false};
    ask({type: `${type}-request`, operation, scope, sequence, body: packet.subarray(32)}, [packet.buffer]);
    return 0;
  }
  return {dispatch, acknowledge, dispose};
}
