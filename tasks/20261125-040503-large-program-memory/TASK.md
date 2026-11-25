# A large program is held three times while it starts: the kernel's file, V8's copy of the bytes, and the sandbox

- STATUS: OPEN
- PRIORITY: 70
- TAGS: core,memory,0.1.9

Measured by the Ladybird agent (2026-11-25, `port/ladybird` `de8c48b22`'s task). The setup: Chromium, a
default session, Ladybird's 193 MB program on a one-screen page; the renderer is at 2.05 GB.

The program is held three times:
- as the kernel's file: 232 MB of Ladybird's package files in the kernel's 440 MB;
- as V8's copy of the bytes, in the Worker `page/process-supervisor.mjs` compiles every module of
  16 MB or more in: partition_alloc, about the program's size, plus the compiled code
  ([anon:v8], 78-152 MB);
- about 190 MB more in V8's sandbox while it starts, given back after; most likely the bytes on
  their way to that Worker, not proven.

Together that is about 0.4-0.6 GB of a browser tab.

## Done when

A large program's bytes are held at most twice while it runs (the kernel's file and V8's), each
copy measured before and after in Chromium and Firefox. Or the task says, with numbers, why a
copy must stay.
