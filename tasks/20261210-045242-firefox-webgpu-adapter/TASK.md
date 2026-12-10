# Firefox's WebGPU uses the integrated AMD GPU instead of the RTX 5070: investigate the options

- STATUS: OPEN
- PRIORITY: 190
- TAGS: gpu,firefox,investigation,0.1.11

## State (10 December 2026)

Open, not started. The owner, 10 December: "One thing thats been problematic since the start is
regarding webgpu in firefox. It picks the embedded one instead of my nvidia card, and I can't change
it. This makes firefox a lot slower for gpu stuff. Create a task to investigate and check what the
options are."

## Known

- This machine: NVIDIA RTX 5070 (`10de:2f04`, 01:00.0) and an AMD integrated GPU (`13c0`,
  0c:00.0). Firefox 159.0.1 from the snap (`/usr/bin/firefox`). Vulkan drivers in
  `/usr/share/vulkan/icd.d`: `nvidia_icd.json` and Mesa's (`radeon`, `intel`, `lvp`, `virtio`);
  implicit layers: `VkLayer_MESA_device_select`, `nvidia_layers`.
- The page asks for the discrete adapter: `requestAdapter({ powerPreference: "high-performance" })`
  in `host/gpu/gpu.mjs` and `host/gpu/worker.mjs`. WebGPU gives a page no other choice: no adapter
  list, no device id.
- `20261005-225813-firefox-adapter` (closed 7 October) concluded that Firefox's WebGPU was on the
  RTX 5070, because `nvidia-smi` listed the owner's Firefox as `C+G` on it. That shows only that
  some Firefox process uses the card, and Firefox's compositor does under Xorg on the NVIDIA card.
  It does not show which Vulkan device wgpu opened in Firefox's GPU process. The owner's report
  says otherwise: treat that conclusion as unproven.
- Firefox hides the adapter's name from the page, so the corner indicator cannot say which card
  it got.
- Under Xvfb with Playwright (`20261005-131646-webgpu-any-gpu`): with "high-performance" Firefox
  got the NVIDIA adapter, without it the integrated one. The owner's desktop Firefox is not
  Playwright's, and runs in a snap.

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
