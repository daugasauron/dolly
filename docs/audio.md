# Audio and microphone

Decoding and mixing stay in Wasm; the browser plays queued PCM and, behind its
own prompt, records the microphone.

```mermaid
flowchart LR
  P["program"] -- "call 129" --> K["host/audio/kernel.c<br/>a lease per process"]
  K -- "dolly_audio_dispatch" --> L["provider.mjs<br/>in the kernel's Worker"] -- "shared ring" --> A["worklet.mjs<br/>the audio thread"]
  M["microphone"] -- "browser prompt" --> MP["host/microphone"] --> K2["kernel"] --> P2["program"]
```

| Module | Gives | Bounds | Code |
| --- | --- | --- | --- |
| `audio@0` | Stereo f32 PCM at 48 kHz | 4 streams, 1 s queued each, one a process | [`host/audio/`](../host/audio/module.json) |
| `microphone@0` | Mono PCM of the default input | One capture, 2 s queued; only after the browser's prompt | [`host/microphone/`](../host/microphone/module.json) |

- Operations: OPEN, WRITE, STATUS, CLOSE ([`host/audio/audio.h`](../host/audio/audio.h)).
  A write is whole or `EAGAIN`.
- Exit or a kill ends the stream or the capture.
- The browser may hold playback until the user interacts with the page; a
  program cannot make that happen.
