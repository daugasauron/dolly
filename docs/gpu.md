# GPU

`gpu@0` is an experimental extension for bounded WebGPU command packets. Programs
keep their single `dolly_process_0.call` import; operation 128 selects the GPU
extension, so the base process ABI and its digest are unchanged and older
kernels return `ENOSYS`. It is a small C client, not `webgpu.h`, OpenGL or Vulkan.

```mermaid
flowchart LR
  prog["C program + WGSL"] -- "process call 128" --> kernel["Kernel host/gpu/kernel.c"]
  kernel -- "env.dolly_gpu_dispatch(packet, bytes)" --> bridge["host/gpu/bridge.mjs"]
  bridge --> worker["GPU Worker: host/gpu/worker.mjs"]
  worker --> webgpu["WebGPU device"] --> canvas["OffscreenCanvas to compositor"]
```

- Contract and packet layouts: [`host/gpu/dolly-gpu-0.wat`](../host/gpu/dolly-gpu-0.wat); C
  and JavaScript constants are generated from it. Client: [`host/gpu/gpu.h`](../host/gpu/gpu.h),
  [`host/gpu/client.c`](../host/gpu/client.c), installed by the `libdolly-gpu` package as
  `libdolly-gpu.a`, which `cc` then links by default.
- Two kinds of records. The compact ones carry a whole draw, with layouts derived
  from its pipeline. The explicit ones (`FEATURE_EXPLICIT`) keep WebGPU's object
  model, for a port with one of its own such as Godot's RenderingDevice or wgpu
  (`demos/photocraft/platform/wgpu`, PhotoCraft's backend): texture
  views, bind group and pipeline layouts, whole pipeline descriptors, copies, pass
  state, timestamps, and batches that continue one encoder until `SUBMIT`.
  `LIMITS` reports the features and limits the device was granted.
- A surface opened with `OPEN_OFFSCREEN` (size 0 at OPEN, 48 bytes) is never shown: its
  frames draw into a texture of its own, and each `SUBMIT` that presents keeps the frame (rows
  of width*4 bytes rounded up to 256, in the surface's format) in one of two buffers, mapped
  once the GPU has copied it. A frame is kept in the second buffer, then in the one holding the
  older frame, and not kept while that one is still mapping. `READ` of handle 0 returns a kept
  frame 256 KiB a call: at offset 0 the newest one mapped, waiting only while none is, and that
  same frame at the other offsets. So where mapping takes longer than a frame (35 to 100 ms in
  Chrome), a program reads its frames one late. The texture and both buffers count in the
  scope's quota; `READ` of handle 0 fails with `EINVAL` on a scope without one, or before its
  first frame. libdolly-gpu opens one for a program that shows its frames in a window of its
  own (`dolly_gpu_window_frame` in [`gpu.h`](../host/gpu/gpu.h), which SDL's x11 driver
  defines).
- `SHOW` 1 of an offscreen surface shows its frames on the page instead, as an open surface's
  are, over the display: the page lays the GPU canvas in the display's box, where input still
  goes to the display. None is kept for `READ` then, and each counts in `stats.frames` and is
  paced as a kept one is. `SHOW` 0, the scope's close and its process's exit end it, so a
  program that crashes leaves the display shown; `SHOW` of any other scope fails with `EINVAL`.
  libdolly-gpu sends it while the program's window covers the screen with nothing over it
  (`dolly_gpu_window_covers`, which SDL's x11 driver defines: a fullscreen X window, the topmost
  one shown), so a fullscreen game's frames skip the read-back and the X server's copy. A window
  opened over it, such as the desktop's bar at the top edge, brings the read-back back for as
  long as it is open.
- The page shows one surface, the newest open. Any process may open the first;
  another only a descendant of the process shown, as the display lease
  nests, and the surface below is shown again when it closes. A surface draws
  into a texture of its own, charged to the quota, and the shown one's frame is
  copied into the canvas's texture at `SUBMIT`, just before it is submitted: the
  canvas's texture expires at its next animation frame, which a frame may span
  (a batch continued across packets, a `SUBMIT` waiting for the queue). It goes
  into the canvas's first columns: Firefox 159 lost the device presenting a canvas
  whose width is not a multiple of 32 on NVIDIA's driver (Xid 69, 2026-11-17), so
  the canvas takes the next multiple and the page shows only the frame's width.
- The kernel ([`host/gpu/kernel.c`](../host/gpu/kernel.c)) ties each scope to a process
  and revokes it on exit, abort or forced termination.
- The provider copies each packet before acknowledging it and validates structure
  before executing; WebGPU validates WGSL and pipelines. A batch is answered once
  its records are encoded: WebGPU's validation finishes on the GPU process's
  timeline, which in Chrome took a round trip of 3.6 ms a batch (2026-11-08), so
  its first error reaches the page's console when known and fails the scope's
  next `WAIT`. Accepted batches are not transactions: never replay one after an
  error. A batch's shaders and pipelines are created together and awaited before it
  first sets a pipeline: Chrome compiles them in parallel so, one after another
  when each is awaited in turn (ten of Godot's pipelines in 39 ms against 88,
  2026-11-09).
- Quotas: 8 scopes with one pending request each, 1 MiB packets of at most 1,024
  records (clients check `CAPABILITIES` before exceeding 256), shaders as large
  as a packet holds, 65,536 objects per scope (Godot's editor held 9,502), 1 GiB
  per buffer, 4 GiB of buffers and textures in total, 16 bindings in a compact
  record and 128 in an explicit layout, and 64
  queued submissions per scope, 3 presented frames not yet shown per surface
  scope, before the next batch waits. The page shows one frame per animation
  frame: Chrome's canvas also waits for its compositor, Firefox's does not, and
  its frame loops ran at 1,346 frames a second before (60 since; NVIDIA RTX 5070,
  2026-11-08). Released handles are invalid at
  once; their allocation stays charged until the GPU finishes.
- `CAPABILITIES` returns a fixed 128-byte record of feature bits and
  device-clamped limits: frame capture (16), BGRA surfaces (32), textured
  rendering (64), large batches (128), BC textures (256), f16 vertices (512),
  explicit records (1024).
- Normal frames go to the compositor without readback. Explicit readback returns
  at most `DOLLY_GPU_REPLY_BYTES`, 256 KiB, per call; `CAPTURE_FRAME` copies the caller's
  own surface rectangle into its buffer. The kernel keeps a reply of that size for each of
  the 8 scopes (2 MiB of its memory), and each `dolly_gpu` holds one (with its 1 MiB
  packet). A 1280x720 frame comes back in 15 calls; at 64 KiB it took 57, and each call
  costs a quarter of a millisecond in both browsers.
- No packet names a URL, DOM node, host pointer or native process. Shader time and
  driver memory are not bounded; device loss depends on the browser. A failed
  GPU Worker wakes pending calls with `EIO`.

## Enabling WebGPU

While `gpu@0` is enabled, the page shows the adapter its programs get: `GPU`
with the name the browser gives, `Software adapter, not a GPU` for a fallback
adapter, SwiftShader or llvmpipe, or `No GPU` with the reason and a link
here, followed by whether the adapter has `shader-f16`. Guest frames cannot
cover it, and it takes no clicks except on that link. Like the page's other
indicators ([`page-indicators.mjs`](../page/page-indicators.mjs)) it shows for
ten seconds once the page is ready and again when the adapter state changes,
`No GPU` stays, and `Ctrl+Shift+F` shows or hides it; no program can. A
session without the module has no such indicator: `nena disable gpu` removes
it, and a refused `nena enable gpu` prints its reason and shows none. Without
`navigator.gpu` or an adapter, `gpu@0` is still admitted and grants nothing:
the page says so once in its status line, the indicator stays on `No GPU`, and
`OPEN` fails with `ENODEV`, so a program can fall back (Xonotic draws with its
software rasterizer). In a session without `gpu@0`, calls fail with `ENOSYS`.

The page and the GPU Worker ask for one adapter with
`powerPreference: "high-performance"`, which selects the discrete GPU of a
laptop or desktop with two; the browser decides, and the page grants no way to
pick another. Optional features (`shader-f16`, `subgroups`, `timestamp-query`,
BC textures) and raised limits are requested only where the adapter has them,
and `CAPABILITIES` reports what the device got.

Measured on Linux with an NVIDIA RTX 5070 (driver 580) and an AMD integrated
GPU (Chrome 151, Firefox 156, 2026-10-05; Chrome's row again in Chrome 156 on
2026-11-02):

| Browser | Enable | `high-performance` gets | `shader-f16` |
| --- | --- | --- | --- |
| Chrome | `--enable-unsafe-webgpu --enable-features=Vulkan --use-angle=vulkan`, or the matching `chrome://flags` | NVIDIA (`nvidia blackwell`); without a preference too | no: Dawn enables it on NVIDIA Vulkan only from driver 615.71 ([crbug.com/42251215](https://crbug.com/42251215)) |
| Firefox | `dom.webgpu.enabled` in `about:config` | NVIDIA, unnamed; without a preference the integrated GPU | yes |

Without the enable step neither browser offers WebGPU. Headless Chrome with
`--disable-gpu --enable-unsafe-webgpu`, as the core browser tests run, gets the
SwiftShader software adapter (`isFallbackAdapter`, no `shader-f16`). Firefox
hides every adapter name, so its indicator says `unnamed WebGPU adapter`.
Firefox settles `mapAsync` and `onSubmittedWorkDone` when its queue next
submits, or on a 100 ms timer
([bug 1870699](https://bugzilla.mozilla.org/show_bug.cgi?id=1870699)). While a
presented frame, a `WAIT` or a map is pending, the provider makes empty
submissions (at 2, 5, 10, 20 and 40 ms): in Godot's editor a submission's
completion came at p90 10 ms instead of 74 (2026-11-09).

To force an adapter for a test: Chrome takes
`--use-webgpu-power-preference=force-low-power` (the integrated GPU) or
`--use-webgpu-adapter=swiftshader`; Firefox takes the Mesa device-select layer,
`MESA_VK_DEVICE_SELECT='1002:13c0!'` (or the NVIDIA `10de:2f04!`, or `10005:0!`
for the lavapipe software adapter), with PCI IDs from `lspci -nn`. Playwright
drives the installed Firefox with `channel: "moz-firefox"`; its bundled Firefox
build returns no adapter under Xvfb. A snap's Firefox has a /tmp of its own, so
the tests' launcher (`launchInstalledFirefox` in
[`browser.mjs`](../test/browser.mjs)) makes Playwright's profile under `build/`.
Under Xvfb, Firefox shows no WebGPU canvas, on the main thread or a worker's, neither
on the X display nor in Playwright's screenshots: tests there read frames back
(`CAPTURE_FRAME`, or a program's own readback) instead of looking at the page.
