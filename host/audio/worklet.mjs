import { audioRing, FRAMES, GAP_FRAMES, GAPS, PLAYING, READ, STREAM, WRITTEN } from "./ring.mjs";

// The audio thread's side of audio@0: plays one slot's ring. Silence between two samples of a
// stream is a gap, counted once sound goes on.
class DollyAudio extends AudioWorkletProcessor {
  silent = 0;
  constructor({ processorOptions: { ring } }) {
    super();
    Object.assign(this, audioRing(ring));
  }
  process(inputs, [[left, right]]) {
    const { head, samples } = this;
    // In this order: a count read before the stream it is found with is that stream's, since the Worker
    // takes the old name away before it starts the count again, and names the next stream after.
    const written = Atomics.load(head, WRITTEN), stream = Atomics.load(head, STREAM);
    if (stream !== Atomics.load(head, PLAYING)) {
      for (const word of [READ, GAPS, GAP_FRAMES]) Atomics.store(head, word, 0);
      this.silent = 0;
      Atomics.store(head, PLAYING, stream);
      return true;
    }
    if (!stream) return true;
    const read = Atomics.load(head, READ), frames = Math.min(left.length, (written - read) >>> 0);
    for (let i = 0; i < frames; ++i) {
      const from = ((read + i) & (FRAMES - 1)) * 2;
      left[i] = samples[from]; right[i] = samples[from + 1];
    }
    Atomics.store(head, READ, read + frames);
    if (frames && this.silent) {
      Atomics.add(head, GAPS, 1); Atomics.add(head, GAP_FRAMES, this.silent);
      this.silent = 0;
    }
    if (read || frames) this.silent += left.length - frames;
    return true;
  }
}
registerProcessor("dolly-audio", DollyAudio);
