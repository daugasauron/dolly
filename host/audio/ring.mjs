// A stream of audio@0 in memory shared by the kernel's Worker, which writes it, the audio thread, which
// reads it, and the page, which says whether sound runs. No program's memory: programs reach it only
// through the provider's checks. The head's words: frames written and frames read, which wrap at 2^32,
// the page's STATE, CLOSED once the stream ended, and the gaps heard, their count and their frames.
export const WRITTEN = 0, READ = 1, STATE = 2, CLOSED = 3, GAPS = 4, GAP_FRAMES = 5;
export const RUNNING = 1;
const WORDS = 6;
// A power of two, so that the positions' wrap falls on the ring's; DOLLY_AUDIO_QUEUE_FRAMES of them are used.
export const FRAMES = 65536;
export function audioRing(buffer = new SharedArrayBuffer(WORDS * 4 + FRAMES * 2 * 4)) {
  return { buffer, head: new Int32Array(buffer, 0, WORDS), samples: new Float32Array(buffer, WORDS * 4) };
}
