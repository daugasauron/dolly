import * as A from "./abi.mjs";
import { DOLLY_ERRNO as E } from "./abi.mjs";
import { audioRing, FRAMES, heard, READ, RUNNING, STATE, STREAM, WRITTEN } from "./ring.mjs";

const fail = errno => { throw Object.assign(new Error("Audio request failed"), {errno}); };
const response = size => new Uint8Array(size);

// audio@0 in the kernel's Worker: each stream's samples go into its slot's ring, which the audio thread
// reads (worklet.mjs), so a program's writes and questions wait for nothing the page does. The rings are
// the page's, one a slot; none where the browser cannot play them.
export function createAudioProvider({ rings }) {
  const slots = rings.map(audioRing), streams = new Map(), generations = new Uint32Array(A.DOLLY_AUDIO_SLOTS);

  // The audio thread's count of frames read wraps at 2^32; played does not.
  function position(scope, stream) {
    const read = heard(stream.head, scope, READ);
    stream.played += (read - stream.read) >>> 0;
    stream.read = read;
    return { queued: (Atomics.load(stream.head, WRITTEN) - read) >>> 0, played: stream.played };
  }
  function release(scope) {
    const stream = streams.get(scope);
    if (!stream) return;
    streams.delete(scope);
    Atomics.store(stream.head, STREAM, 0);
  }
  // A request the lease bridge checked: the packet's operation, scope and
  // sequence (dolly_device_header) and its body.
  function dispatch({ operation: op, scope, sequence, body }) {
    try {
      const view = new DataView(body.buffer, body.byteOffset, body.byteLength);
      const slot = (scope - 1) % A.DOLLY_AUDIO_SLOTS;
      let stream = streams.get(scope), result;
      if (op === A.DOLLY_AUDIO_OPEN) {
        if (body.length) fail(E.EINVAL);
        if (scope <= generations[slot]) fail(E.ESTALE);
        if ([...streams.keys()].some(key => (key - 1) % A.DOLLY_AUDIO_SLOTS === slot)) fail(E.EBUSY);
        if (!slots.length) fail(E.ENODEV);
        stream = {...slots[slot], sequence, read: 0, played: 0};
        Atomics.store(stream.head, WRITTEN, 0);
        Atomics.store(stream.head, STREAM, scope);
        streams.set(scope, stream); generations[slot] = scope;
        result = response(16);
        const output = new DataView(result.buffer);
        output.setBigUint64(0, BigInt(scope), true);
        output.setUint32(8, A.DOLLY_AUDIO_RATE, true); output.setUint32(12, A.DOLLY_AUDIO_CHANNELS, true);
      } else {
        if (!stream) fail(E.EBADF);
        if (sequence <= stream.sequence) fail(E.ESTALE);
        stream.sequence = sequence;
        if (op === A.DOLLY_AUDIO_WRITE) {
          if (body.length < 8) fail(E.EINVAL);
          const frames = view.getUint32(0, true);
          if (frames < A.DOLLY_AUDIO_MIN_FRAMES || frames > A.DOLLY_AUDIO_MAX_FRAMES ||
              view.getUint32(4, true) || body.length !== 8 + frames * 8) fail(E.EINVAL);
          for (let at = 8; at < body.length; at += 4) if (!Number.isFinite(view.getFloat32(at, true))) fail(E.EINVAL);
          if (position(scope, stream).queued + frames > A.DOLLY_AUDIO_QUEUE_FRAMES) fail(E.EAGAIN);
          const written = Atomics.load(stream.head, WRITTEN);
          for (let i = 0; i < frames; ++i) {
            const to = ((written + i) & (FRAMES - 1)) * 2;
            for (let channel = 0; channel < A.DOLLY_AUDIO_CHANNELS; ++channel)
              stream.samples[to + channel] = Math.max(-1, Math.min(1, view.getFloat32(8 + (i * 2 + channel) * 4, true)));
          }
          Atomics.store(stream.head, WRITTEN, written + frames);
          result = response(4); new DataView(result.buffer).setUint32(0, frames, true);
        } else if (op === A.DOLLY_AUDIO_STATUS) {
          if (body.length) fail(E.EINVAL);
          const { queued, played } = position(scope, stream);
          result = response(16);
          const output = new DataView(result.buffer);
          output.setUint32(0, queued, true); output.setUint32(4, Atomics.load(stream.head, STATE) === RUNNING ? 1 : 2, true);
          output.setBigUint64(8, BigInt(played), true);
        } else if (op === A.DOLLY_AUDIO_CLOSE) {
          if (body.length) fail(E.EINVAL);
          release(scope); result = response(0);
        } else fail(E.ENOSYS);
      }
      return {bytes: result, error: 0};
    } catch (error) {
      if (!error.errno) console.warn("Dolly audio:", error);
      return {bytes: response(0), error: error.errno ?? E.EIO};
    }
  }
  return {dispatch, release, close() { for (const scope of [...streams.keys()]) release(scope); }};
}
