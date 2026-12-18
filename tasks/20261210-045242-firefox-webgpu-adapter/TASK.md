# Firefox's WebGPU uses the integrated AMD GPU instead of the RTX 5070: investigate the options

- STATUS: CLOSED
- PRIORITY: 40
- TAGS: gpu,firefox,investigation,0.1.11

## State (10 December 2026, 14:15)

Investigated, every option measured (below), `docs/gpu.md` says how to check and switch. Waits for
the owner's one look (end of this section); close after it.

Dolly's pages already get the RTX 5070 in Firefox. `gpu@0` asks for `powerPreference:
"high-performance"`; Firefox 159 passes it to wgpu unchanged, and wgpu sorts the Vulkan adapters
discrete first for it. What reads as "Firefox picks the integrated GPU" is the adapter of a page
that asks for nothing, which is also `about:support`'s "WebGPU Default Adapter" row: the first device
in Vulkan's order, which Mesa's device-select layer starts with the boot display device, here the
AMD. Measured in the snap's Firefox on this machine: 31,939 GFLOP/s for a Dolly-like request
(RTX 5070), 549 GFLOP/s for a page without a preference (AMD).

What works for pages without a preference: `MESA_VK_DEVICE_SELECT=10de:2f04` in Firefox's launch
environment (the snap passes it through), kept by a copy of the snap's desktop file whose `Exec=`
starts with `env MESA_VK_DEVICE_SELECT=10de:2f04`. The same no-preference load: 549 → 29,286
GFLOP/s (31,392 launched from such a desktop file). Dolly's own load is the same before and after.
No `about:config` preference chooses the adapter.

Left for the owner, one step: in `about:support`, Graphics, the "WebGPU Default Adapter" row should
say `"wgpuDeviceType": "IntegratedGpu"` (the no-preference adapter), and while a Dolly GPU program runs,
`nvidia-smi` should list Firefox as `C+G`. If pages other than Dolly's should use the RTX 5070 too,
apply the desktop-file override in `docs/gpu.md`.

## Known

- The owner, 10 December: "One thing thats been problematic since the start is regarding webgpu in
  firefox. It picks the embedded one instead of my nvidia card, and I can't change it. This makes
  firefox a lot slower for gpu stuff. Create a task to investigate and check what the options are."
- This machine: NVIDIA RTX 5070 (`10de:2f04`, 01:00.0) and an AMD integrated GPU (`13c0`,
  0c:00.0, `boot_vga` 1). Firefox 159.0.1 from the snap (rev 9171, `/usr/bin/firefox`), Mesa from
  the `mesa-2404` content snap (25.2.8). Xorg runs on the RTX 5070 (`prime-select`: `nvidia`).
- Inside the snap, Vulkan sees Mesa's drivers and device-select layer from `$SNAP/gpu-2404`, and
  NVIDIA's driver through snapd's `/var/lib/snapd/lib/vulkan/icd.d/nvidia_icd.json`. The host's
  `/usr/share/vulkan/icd.d` and NVIDIA's `nvidia_layers.json` (`VK_LAYER_NV_optimus`) are not
  visible there.
- The page asks for the discrete adapter: `requestAdapter({ powerPreference: "high-performance" })`
  in `host/gpu/gpu.mjs` and `host/gpu/worker.mjs`. WebGPU gives a page no other choice: no adapter
  list, no device id.
- `20261005-225813-firefox-adapter` (closed 7 October) saw the owner's Firefox as `C+G` with
  2,212 MiB on the RTX 5070. The compositor alone shows as `G` (the owner's Firefox today, 142-200
  MiB); a Firefox under Xvfb, with no compositor on the card, shows as `C+G` exactly while it has a
  WebGPU device there. So that reading was a WebGPU device on the RTX 5070.

## Source (Firefox 159.0.1, `FIREFOX_159_0_1_RELEASE`)

- `dom/webgpu/Instance.cpp` `RequestAdapter` maps `powerPreference` to wgpu's (`None` when absent)
  and sends it with `forceFallbackAdapter` (`wgpu_client_request_adapter`, `client.rs`).
- `gfx/wgpu_bindings/src/server.rs`: on Linux, `RequestAdapter` calls wgpu-core's
  `request_adapter` over the instance's backends. Only Windows picks a device itself (the
  compositor's D3D12 LUID). Linux builds have only the Vulkan backend.
- `third_party/rust/wgpu-core/src/instance.rs` `request_adapter`: `HighPerformance` sorts discrete
  first, `LowPower` integrated first, `None` keeps the enumeration order and takes the first.
- Mesa's device-select layer (`src/vulkan/device-select-layer/device_select_layer.c`, 25.2.8)
  moves its default device to the front: `MESA_VK_DEVICE_SELECT`, else `DRI_PRIME`, else the
  Wayland compositor's or the X server's device (DRI3), else the boot VGA device. A trailing `!`
  or `MESA_VK_DEVICE_SELECT_FORCE_DEFAULT_DEVICE=1` hides the others; `NODEVICE_SELECT=1` turns
  the layer off, and the Vulkan loader then sorts discrete GPUs first.
- `about:support` (`Troubleshoot.sys.mjs`) shows `requestAdapter({})` and
  `requestAdapter({ forceFallbackAdapter: true })`, with the `[ChromeOnly]` `wgpu*` names.
- Pages get empty `vendor`, `architecture`, `device` and `description`, and fixed subgroup sizes
  (`Adapter.cpp`). Prefs: `dom.webgpu.enabled` (off by default on Linux), `dom.webgpu.wgpu-backend`
  (backends only), `gfx.webgpu.ignore-blocklist`; none chooses or filters a device.
- wgpu-core's `request_adapter` reads no environment variable (`WGPU_ADAPTER_NAME` and
  `WGPU_POWER_PREF` are for programs that use the `wgpu` crate's helpers).

## Measured (10 December 2026)

Snap Firefox 159.0.1 in Xvfb `:151`, a fresh profile per run, launched with the environment given.
Evidence in `work/evidence-2026-12-10/firefox-adapter/`: `probe.js` (a page), `run.sh`,
`options.sh`, `options2.sh`, `results/options-summary.txt`, the owner's Firefox read only in
`owner-firefox-readonly.txt`.

The probe requests an adapter per preference, then runs 5 s of FMA compute on one. Firefox's
adapter info is empty and the features are the same; the limits tell the cards apart
(`maxComputeWorkgroupStorageSize`/`maxTextureDimension2D`): 49152/32767 RTX 5070, 65536/16384
AMD, 32768/16384 lavapipe. The device that did the work comes from the Firefox's amdgpu `fdinfo`
engine time and its SM % in `nvidia-smi pmon`; in every run exactly one of the two moved.

| Launch environment | none | low-power | high-performance | fallback | Load without a preference |
| --- | --- | --- | --- | --- | --- |
| nothing (before) | AMD | AMD | RTX 5070 | lavapipe | 549 GFLOP/s, AMD engine 97 % busy |
| `MESA_VK_DEVICE_SELECT=10de:2f04` | RTX 5070 | AMD | RTX 5070 | lavapipe | 29,286, SM 88 % |
| the same from a desktop file, `Exec=env MESA_VK_DEVICE_SELECT=10de:2f04 /snap/bin/firefox %u` (`gio launch`) | RTX 5070 | AMD | RTX 5070 | lavapipe | 31,392 |
| `MESA_VK_DEVICE_SELECT='10de:2f04!'` | RTX 5070 | RTX 5070 | RTX 5070 | none | 29,218 |
| the same through `snap run firefox` | RTX 5070 | RTX 5070 | RTX 5070 | none | 29,267 |
| `VK_DRIVER_FILES=/usr/share/vulkan/icd.d/nvidia_icd.json` (the host's path) | none | none | none | none | no WebGPU: no such file in the snap |
| `VK_DRIVER_FILES` or `VK_ICD_FILENAMES=/var/lib/snapd/lib/vulkan/icd.d/nvidia_icd.json` | RTX 5070 | RTX 5070 | RTX 5070 | none | 27,039 |
| `__VK_LAYER_NV_optimus=NVIDIA_only` | AMD | AMD | RTX 5070 | lavapipe | 549: no effect, the layer is not in the snap |
| GNOME's "Launch using Discrete Graphics Card" (`__NV_PRIME_RENDER_OFFLOAD=1 __GLX_VENDOR_LIBRARY_NAME=nvidia`, from `switcherooctl list`) | AMD | AMD | RTX 5070 | lavapipe | 549: no effect |
| `DRI_PRIME=1` | RTX 5070 | AMD | RTX 5070 | lavapipe | 29,286 |
| `NODEVICE_SELECT=1` | RTX 5070 | AMD | RTX 5070 | lavapipe | 27,034 |

- The `high-performance` load, which is what Dolly asks for, ran at 31,939 GFLOP/s on the RTX 5070
  with no option (AMD engine idle) and the same with every option. The spread from 27,000 to 31,000
  comes from lane B's GPU tests sharing the card.
- Each Firefox's `/proc/PID/environ` held the variable given: the snap passes the launch
  environment through. GNOME choosing `~/.local/share/applications/firefox_firefox.desktop` over the
  snap's file of the same name is XDG's rule; it was not tried in the owner's shell.
- Not needed: a Firefox outside the snap (the snap exposes both cards and honours the
  preference). Described only: PRIME is already `nvidia` and decides the display server, not
  Vulkan's order. The firmware's primary display (boot VGA) on the RTX 5070, or the iGPU disabled,
  would make it the default device for every program.
- The owner's running Firefox, read only: it has no GPU process, so WebGPU runs in the parent. It
  shows as `G` on the RTX 5070 with no WebGPU device open now, and holds four amdgpu descriptors
  with 4 KiB of VRAM and no engine time (radv's device enumeration, no device). Its default device
  on the owner's display depends on whether NVIDIA's X driver gives Mesa a DRI3 device. That was
  not tried, because `:1` is the owner's; `about:support` shows it.
- Page side: there is nothing beyond `powerPreference`. The limits that tell these two cards apart
  identify no card elsewhere, so the indicator's "unnamed WebGPU adapter" stays.
- A readback round trip (dispatch, copy, `mapAsync`) took 100.1 ms on the RTX 5070: Firefox's
  100 ms completion poll, which `host/gpu/worker.mjs` already shortens with empty submissions
  (bug 1870699). The probe batches its waits for the same reason.

## Work

1. Establish, by evidence that does not depend on the hidden name, which Vulkan device the
   owner's desktop Firefox uses for WebGPU, and in which conditions. For example:
   - `about:support`'s WebGPU section;
   - per-device load while a GPU-heavy Dolly page runs (`nvidia-smi pmon`, the AMD card's
     `gpu_busy_percent` in sysfs);
   - a timing probe on both adapters;
   - limits and features that differ between the two cards.
2. Find out how Firefox picks the device: whether it honours `powerPreference` on Linux, and in
   which version. Read Firefox's and wgpu's source.
3. Check each option that could make it use the RTX 5070, measured in the owner's snap Firefox:
   - Firefox prefs in `about:config`, if any choose or filter the WebGPU adapter;
   - the Vulkan launch environment: `MESA_VK_DEVICE_SELECT='10de:2f04!'`,
     `VK_DRIVER_FILES`/`VK_ICD_FILENAMES` limited to `nvidia_icd.json`,
     `__VK_LAYER_NV_optimus=NVIDIA_only`;
   - whether the snap passes that environment through, and how to make it stick (a desktop file
     override, `snap run` with the environment);
   - Firefox outside the snap (Mozilla's tarball or .deb), if the snap is the obstacle;
   - the system's own choice: the PRIME/offload settings and the iGPU in the BIOS, as a last
     resort and only described.
4. The page side: whether Dolly can do anything beyond `powerPreference` (nothing is expected,
   since WebGPU has no adapter choice), and what the indicator can truthfully say in Firefox.

## Done when

- The owner's Firefox's adapter is known, with its evidence.
- Each option above has been checked and recorded as working, not working or not applicable.
- The working one is measured: the same GPU workload before and after.
- `docs/gpu.md` says how a Firefox user on a machine with two GPUs checks and switches.
- No browser authority was added, and no upstream bug was filed.

## Closed (18 December 2026, 18:59)

Not done: Firefox's choice of adapter is its own; the finding is above.
