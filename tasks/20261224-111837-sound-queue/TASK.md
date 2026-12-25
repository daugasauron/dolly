# audio@0 lets every program with live sound crackle until it writes its own queue keeper

- STATUS: OPEN
- PRIORITY: 260
- TAGS: audio,host-modules,unlock

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

**Mended on `round/speed`, 25 December** (way 4): each stream is a ring of a fixed size which the audio thread reads (`host/audio/worklet.mjs`) and the
kernel's Worker writes, so a write or a question waits for nothing the page does. No change to the contract. `test/audio-browser.mjs` passes five
times of five in Chrome and in Firefox (06:16 to 06:21, load 38 to 52): two programs at once, one killed while both play, a queue run dry, a wild
index in the ring, a kernel that opens and closes without end. Firefox was tested with a sound server that plays into nothing. **Not tried:** a phone,
Safari, a person's ear.

## The finding

- **What stopped it:** a program that makes sound as it goes has to decide how much waits for the speakers. Three demos kept 1024 frames (21 ms), asked `dolly_audio_get_status` and wrote 128 frames at a time: two answers of the page for each 2.7 ms. Where answers come later than that, the queue never fills again.
- **Measured** (Chrome 156, 24 December, load average 40 to 54, gaps counted in the page between one buffer's end and the next one's start):
  - the bowl, 1024 frames, 128 at a time: 62 gaps, 979 ms in all, longest 59 ms, in one play of about 140 s. The program's own count in an earlier play of the same image was 24: it sees only a queue that is empty when it asks, not one under 10 ms (by reading the code; not separated in the count).
  - chimes with `speaker.c` (all that is missing in one write, 3072 frames kept, more where answers come late): 1 gap of 21 ms, at the start. Another program, so not a strict before and after.
  - a simulated page (20 s, answers of 2 ms, one in fifty up to 30 ms late): dry 3549 times before, 2 times after.
- **Where:** `host/audio/provider.mjs`: each write becomes one `AudioBufferSourceNode`, which starts at `max(stream.end, now + 0.01)`. So a write that arrives with less than 10 ms (480 frames) left makes a gap though the queue never was empty: half of a 21 ms queue is not usable, and no program can see it from `status`. `queued_frames` follows `currentTime`, which moved 10.7 ms at a time here, so `speaker.c` keeps the smallest of its last 200 ms of counts to know what waits.
- **What it would unlock:** live sound right the first time, for every demo with sound; about 80 lines less in each.
- **Ways to do it**, smallest first:
  1. `status` also gives the gaps since the stream was opened (count and frames), which the page knows exactly. A program and a test could then see a crackle. A new word in the reply is a new version of the contract.
  2. Start at `stream.end` whenever that is still ahead of `now`, and keep the 10 ms for a queue that did run dry. One line of the page, no change to the contract; whether Chrome then starts late buffers cleanly is to be measured.
  3. `speaker.c` as a library beside `dolly-audio`: a program gives a function that fills frames. No change to the contract. Seven recipes carry the same file today (25 December: bells, chimes, glass-harp, kintsugi, sand-figures, still-life, thunder).
  4. A ring of samples in shared memory, read by an AudioWorklet: a write is then no question to the page at all. That needs a review of what the worklet may read. Guess: it would allow about 10 ms, since the page's own thread is no longer in the way.
- **How to know it's done:** a browser test where the page's thread is held 40 ms once a second for 20 s: no gap in the page's count, with a program of ten lines.
- **One thing that makes the page answer late, measured:** work on the page's own thread. The storm (thunder, `speaker.c`, 24 December 21:38 to 21:44, load 8 to 12), two plays of 40 s each: beside a page that does nothing 0 and 0 gaps; beside a script in the page that reads every frame back with `getImageData` 281 and 307 gaps (16.3 s and 20.9 s, longest 277 ms), with 37 and 146 page tasks over 50 ms. An embedding page that is busy does the same to any program with sound. Way 4 would end that; ways 1 to 3 would not.
