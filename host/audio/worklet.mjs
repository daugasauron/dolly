import { audioRing, CLOSED, FRAMES, GAP_FRAMES, GAPS, READ, WRITTEN } from "./ring.mjs";

// The audio thread's side of audio@0: plays one stream's ring. Silence between two samples of an open
// stream is a gap, counted once sound goes on.
class DollyAudio extends AudioWorkletProcessor {
  silent = 0;
  constructor({ processorOptions: { ring } }) {
    super();
    Object.assign(this, audioRing(ring));
  }
  process(inputs, [[left, right]]) {
    const { head, samples } = this;
    if (Atomics.load(head, CLOSED)) return false;
    const read = Atomics.load(head, READ), frames = Math.min(left.length, (Atomics.load(head, WRITTEN) - read) >>> 0);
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
