# Demo video: Pi on the desktop writes a Mojo program whose kernels run on the GPU through WebGPU, CPU against GPU timed, the device named

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: mojo,gpu,recording,pi,desktop,0.1.11

## Closed, 15 December 2026

Demo video, done: both cuts are in work/videos-2026-12-10/mojo-gpu/ (READY.log). The 11b cut and its
page text (demos-entry-11b.txt) go on 0.1.11's demos page as a step of that release, not as an open
task.

## State (11 December 2026)

Done:
- mojo-gpu.mp4 (5:04, round 11a): on v0.1.10's demos page.
- mojo-gpu-11b.mp4 (5:14, round 11b): "device: nvidia blackwell", 30.5x and then 46.9x faster on the
  GPU than on one CPU thread, puzzles 1 and 4, captions checked against the take. Its poster and page
  text (demos-entry-11b.txt) go with it.
- Both are in work/videos-2026-12-10/mojo-gpu/ (READY.log).

Decided:
- The 11b cut goes on 0.1.11's demos page.
- v0.1.10 keeps its own cut, which prints "Device: WebGPU" as v0.1.10 does.

Notes:
- Both takes are Pi on Opus 5.5. The 11b take ran through OpenRouter, because api.anthropic.com
  rejects ~/.claude-api (401 invalid x-api-key, since the night of 10-11 December; the owner is to
  renew it).
- API cost was $3.35 in total.
- No key is in any frame, log or file. The test-browser profiles that saw the keys are deleted.

Close with 0.1.11's demos page.

## State (10 December 2026)

Open. A dedicated video agent works on it from 14:35 on 10 December, beside the two lanes and another
port. Its files are in work/videos-2026-12-10/mojo-gpu/.

The owner, 10 December, after seeing the rehearsal cut (mojo-gpu-fallback.mp4): "The mojo video is
great, want to make sure it's included in the next release." Then: "Yeah just do that, the demo
videos are an exception to the 'published version never changes'".

- Done 10 December 17:09: the cut (work/videos-2026-12-10/mojo-gpu/mojo-gpu.mp4, 5:04, captions
  checked against the source) is live at https://slopshare.dev/v0.1.10/agents/, in its own section
  "Mojo on the GPU". It was published as follows:
  - showcase/0.1.10-mojo 358d08228, merged into main as 02eff19c7;
  - v0.1.10's sealed release re-accepted in Chrome and published as 84373f48;
  - deployed, both domains booted, the new files verified;
  - the archive's v0.1.10 swapped, and the GitHub notes name the list 1c7e070c;
  - work/release-0.1.10/showcase-mojo.sh and .log; the rule in e0e6c81b6.
  It prints "Device: WebGPU", as v0.1.10 does.
- Left: the take on round 11b's images, which names the device ("nvidia blackwell"), for v0.1.11's
  demos page. It replaces this cut there.

## The owner's request (10 December 2026)

"I want a new demo video that demonstrates a developer creating a mojo program that runs on GPU
through WebGPU. I want it to compare the performance of runnign the kernels on CPU and GPU to prove
that it's actually working, maybe also print like "DeviceName" or something. The code in the video
should be easy enough to understand, not a blob of stuff that shows up for 5 seconds.. If theres
more time you could also show how to do some of the example problems of the "learn mojo programs".
I want the demo to be ran by a pi agent in the desktop that runs tmux with a shell/nvim in a
terminal window. Use a NEW separate subagent for this demo video." Then: "I also want the mojo video to explain how the Mojo
WebGPU backend works and show it in the code."

## Done when

- A finished video is in work/videos-2026-12-10/mojo-gpu/, with a line in its READY.log. In it:
  - Pi, on Dolly's desktop, drives tmux in a terminal window: nvim for a short Mojo program, a
    shell that builds and runs it;
  - the program prints the device's name and times the same kernel on the CPU and on the GPU;
  - the code stays readable on screen long enough to follow;
  - how the Mojo WebGPU backend works is explained, and shown in its code: a kernel compiled to
    WGSL, made a constant of the program, handed to gpu@0 by libmojo-gpu.
- No key is in any frame, log or saved session.
- What it cost (API dollars, recording time) is recorded here.
