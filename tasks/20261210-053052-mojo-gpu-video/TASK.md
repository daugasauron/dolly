# Demo video: Pi on the desktop writes a Mojo program whose kernels run on the GPU through WebGPU, CPU against GPU timed, the device named

- STATUS: OPEN
- PRIORITY: 200
- TAGS: mojo,gpu,recording,pi,desktop,0.1.11

## State (10 December 2026)

Open. A dedicated video agent works on it from 14:35 on 10 December, beside the two lanes and the
newera port. Its files are in work/videos-2026-12-10/mojo-gpu/.

The owner, 10 December, after seeing the rehearsal cut (mojo-gpu-fallback.mp4): "The mojo video is
great, want to make sure it's included in the next release." It goes on v0.1.11's demos page (the
showcase), as the final take on round 11b's images, which names the device.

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
