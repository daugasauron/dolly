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
- Bounds: a scope for each of the kernel's 56 processes, and one canvas. A buffer is as large as the device's `maxBufferSize`; all buffers and textures are counted, and the device bounds them: its out-of-memory answer is the program's `ENOMEM`.
- One scope more than those is refused with `EBUSY`.
- Memory has no share per program: one can take all the card has, and the next one's allocation then fails.
- A scope's requests run one after another, the scopes' beside each other: where one waits (for a
  compile, a map, its queue) the others' go on. Only a batch that draws the surface's next frame
  waits for the frames before it (three at most). `OPEN` waits until ended programs' memory is given back.
- A frame has at most as many pixels as 4096 × 2304, in any shape a texture takes.
- `MAP_READ` is answered at once; the buffer's first `READ` waits until it is mapped.
- An offscreen surface's frames come back to the program (`READ` of handle 0)
  instead of the page: a window on the X desktop. Shown (`SHOW`), the page
  shows them, one present a page frame; with `SHOW_NEWEST` every present is
  done at the page's next frame and the newest shown (a manager that paces itself).
- A buffer of another scope on the same device is imported by its handle
  (`IMPORT`), at most `MAX_IMPORTS` a scope: a window's surface, which its
  manager composes from without a copy through the CPU.
- No adapter: `OPEN` fails with `ENODEV`.
- A lost device (the browser's GPU process restarting, a driver reset): the page says so once, and
  every request of a scope opened on it fails with `ENODEV`, but `CLOSE`, which frees the scope:
  the device and its objects are gone; `CLOSE` and `OPEN` again, on a new device.

## What the browsers offer

`LIMITS` reports what the device was granted, `CAPABILITIES` a part of it. On Linux with an RTX 5070,
25 December 2026:

| | Chrome 156 | Firefox 162 |
| --- | --- | --- |
| `shader-f16` | no | yes |
| subgroups | yes | no |
| `clip-distances` | yes | yes |
| `primitive-index` | yes | no |
| timestamps, indirect draws, BC textures | yes | yes |
| texture formats tier 1 and 2, component swizzle | yes | no |
| Largest buffer, largest storage binding | 4 GiB, 2 GiB | 2 GiB, 2 GiB |
| Workgroup memory | 48 KiB | 48 KiB |
| Immediates: 64 bytes, not passed on | yes | no |

## Enabling WebGPU

Firefox on Linux needs `dom.webgpu.enabled` in `about:config`; Chrome on Linux
needs `--enable-unsafe-webgpu --enable-features=Vulkan --use-angle=vulkan`.

The page asks for `powerPreference: "high-performance"`, and on a machine with
two GPUs Firefox gives it the discrete one. A page that asks for nothing, and
`about:support`'s "WebGPU Default Adapter", get Vulkan's first device instead,
often the integrated GPU. Firefox hides the adapter's name, and no
`about:config` preference chooses it.

- Check: while a GPU program runs, `nvidia-smi` lists Firefox as `C+G` (`G`
  alone is its compositor).
- Switch every page: start Firefox with `MESA_VK_DEVICE_SELECT=VENDOR:DEVICE`,
  the GPU's IDs from `lspci -nn` (`10de:2f04`); a final `!` hides the other
  GPUs. The snap passes it through. To keep it, copy
  `/var/lib/snapd/desktop/applications/firefox_firefox.desktop` to
  `~/.local/share/applications/` and start each `Exec=` line with
  `env MESA_VK_DEVICE_SELECT=10de:2f04`.
