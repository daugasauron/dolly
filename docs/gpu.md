# GPU

`gpu@0`: bounded WebGPU command packets from a C program, drawn over the
display. Experimental: it is the module most likely to change.

```mermaid
flowchart LR
  P["C program + WGSL"] -- "process call 128" --> K["host/gpu/kernel.c"]
  K -- "dolly_gpu_dispatch" --> BR["bridge.mjs"]
  BR --> GW["GPU Worker<br/>worker.mjs"] --> D["WebGPU device"] --> C["canvas over the display"]
```

| Part | Code |
| --- | --- |
| Contract and packets | [`host/gpu/dolly-gpu-0.wat`](../host/gpu/dolly-gpu-0.wat) |
| C client (`libdolly-gpu`) | [`host/gpu/gpu.h`](../host/gpu/gpu.h), [`host/gpu/client.c`](../host/gpu/client.c) |
| Page side | [`host/gpu/bridge.mjs`](../host/gpu/bridge.mjs), [`host/gpu/worker.mjs`](../host/gpu/worker.mjs) |

- Not `webgpu.h`, OpenGL or Vulkan. Compact records carry a whole draw;
  explicit ones keep WebGPU's object model, for Godot's RenderingDevice and
  wgpu.
- Bounds: 8 scopes, 65,536 objects each, 4 GiB in all, one canvas.
- An offscreen surface's frames come back to the program (`READ` of handle 0)
  instead of the page: a window on the X desktop.
- No adapter: `OPEN` fails with `ENODEV`.
