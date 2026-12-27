// A slot of audio@0 in memory shared by the kernel's Worker, which writes a stream's samples, the audio
// thread, which reads them, and the page, which says whether sound runs. The page makes the slots' rings
// once, and each serves one stream after another. No program's memory: programs reach it only through the
// provider's checks. The head's words, each with one writer: the Worker's are the scope of the STREAM that
// has the slot (0: none) and its frames WRITTEN; the page's is STATE; the audio thread's are the stream it
// is PLAYING, that one's frames READ, and the gaps heard in it, their count and their frames.
export const WRITTEN = 0, STREAM = 1, STATE = 2, PLAYING = 3, READ = 4, GAPS = 5, GAP_FRAMES = 6;
export const RUNNING = 1;
const WORDS = 7;
// A power of two, so that the positions' wrap at 2^32 falls on the ring's; DOLLY_AUDIO_QUEUE_FRAMES of them are used.
export const FRAMES = 65536;
export function audioRing(buffer = new SharedArrayBuffer(WORDS * 4 + FRAMES * 2 * 4)) {
  return { buffer, head: new Int32Array(buffer, 0, WORDS), samples: new Float32Array(buffer, WORDS * 4) };
}
// A word of the audio thread's about the stream SCOPE: 0 until it plays that one, which a suspended context never does.
export const heard = (head, scope, word) => Atomics.load(head, PLAYING) === (scope | 0) ? Atomics.load(head, word) >>> 0 : 0;
