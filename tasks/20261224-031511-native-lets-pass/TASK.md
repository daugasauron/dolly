# What a native run takes and Dolly refuses, and how to find it without building an image

- STATUS: CLOSED
- PRIORITY: 170
- TAGS: gpu,tooling,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** Programs for the graphics card are written and tried natively, then built for Dolly. Three agents
lost a run in Dolly to something the native run had taken:

| Who | What | Who refuses it |
| --- | --- | --- |
| 05, the engine (Rust, wgpu) | a pipeline whose layout is made from its shader (`layout: None`) | Dolly's wgpu platform: "gpu@0 has no automatic pipeline layouts" |
| 01 (Mojo, tina) | a buffer copied onto itself | WebGPU's rules |
| 09 (babel) | a constant expression in a shader, told to me as a `smoothstep` whose edges run downwards | Chrome's shader compiler; but see below |

01's and 09's are as the coordinator told them; I did not run theirs again. The engine's lost run was an image of 470 s and its place in the queue.

**Measured** (24 December, RTX 5070, wgpu 30.0.2 on Vulkan, `work/swarm/scratch-05/lets-pass`: 36 small shaders and 10 calls, each tried alone).
Two native devices: "plain" asks for no features and WebGPU's default limits, "all" asks for everything the card has, as many programs do.

Chrome 156 refuses these ten, and native Rust takes them on both devices:

- one buffer written at two bindings of a dispatch
- `dpdx` or `textureSample` under a condition, `textureSample` after a `return`, `workgroupBarrier` under a condition
- `clamp` with low above high, `smoothstep` with both edges the same, though x is known only at run time
- `extractBits(i, 30u, 10u)`, `bitcast<f32>(0x7f800000u)`, a loop without an end

Chrome refuses these five, and native Rust takes them on "all" only: `f64`, a workgroup of 512, `rgba16float` read and written, a uniform at offset 64, a
mapped buffer that is also STORAGE.

Chrome and native Rust both take a layout made from the shader; only Dolly's platform refuses it. Immediates: native "all" and Chrome take them, the platform doesn't.

**A `smoothstep` with falling edges is not refused**: this Chrome takes `smoothstep(1.0, 0.0, x)`, and with a constant x too. What stopped 09 must have been
something near it, such as equal edges; its shader should be looked at before a rule is made of it.

**09, from its log:** Chrome refused one line of `draw.wgsl`, `hash(q.x * 73856093u ^ q.y * 19349663u ^ q.z * 83492791u)`, with "103:39 error: mixing '*' and '^' requires parenthesis";
I put parentheses round each product (b4d7bbc6d). It never refused a `smoothstep` of mine: I turned round five with falling edges as a precaution (0dfa85b5f) and reported them as if they had been refused.

Both refuse the rest that is wrong, so it costs a Rust program nothing: a buffer copied onto itself (01's program is Mojo, whose native path isn't wgpu), rows of
100 bytes, writes and clears of 6 bytes, `1.0 / 0.0`, `sqrt(-1.0)`, `normalize(vec3f(0.0))` and the like, `i / 0u`, reserved names, an index past the end. Nobody refuses
`x / 0.0`, `4000000000u * 2u` or `u32(-1.0)`. Native refuses three that Chrome takes: `const K = smoothstep(...)`, a `smoothstep` with constant falling edges and x, and
arrays of textures.

Again: `python3 cases.py`; natively `lets-pass` and `lets-pass all` (crate in `native/`); Chrome `work/swarm/heavy node page.mjs`.

**The list, from the sources** (`host/gpu/dolly-gpu-0.wat`, `host/gpu/worker.mjs`, `demos/craft/platform/wgpu`, at 8a21c4608). Read, not run,
except where the table above has it.

1. *wgpu calls that need no feature, so nothing warns natively, and that the platform refuses:*
   layouts from the shader and `get_bind_group_layout` on such a pipeline; override constants named by name (only by `@id`); more than one other
   view format for a texture; occlusion queries; `write_texture` into depth or stencil; copies from or to the surface; shaders that aren't WGSL.
2. *Behind a feature the platform says it has:* `TIMESTAMP_QUERY` is offered, but `timestamp_writes` of a pass is refused; only `write_timestamp`
   on the encoder works.
3. *Behind features the platform doesn't offer* (asking for them fails when the device is made, with their names): all but these ten:
   depth clip control, depth32float-stencil8, BC textures, timestamps (also inside encoders), indirect first instance, shader-f16, rg11b10
   renderable, float32 filterable, float32 blendable, 16-bit norm formats. So no immediates, arrays of bindings, `f64`, 64-bit integers, subgroups (`gpu@0`
   has them, the platform doesn't pass them on), draw counts in buffers, texture clears, border colours, pipeline statistics,
   mesh shaders, ray tracing, external textures, atomic storage textures, two-source blending.
4. *Formats:* none of ASTC, ETC2, NV12, P010; vertex formats end at `unorm10-10-10-2` (no single 8- or 16-bit values, no BGRA, no 64-bit).
5. *Bounds of `gpu@0`'s own:* entry names of 64 bytes, 64 constants a pipeline, 128 entries a layout, 16 dynamic offsets a group, 16 vertex
   buffers, 32 attributes, 4096 queries a set, a viewport inside its target, sample counts of 1 and 4.
6. *Said late:* WebGPU's own refusals arrive with the program's next wait, not at the call. A wrong shader is reported some calls after it was made.

**Where.** The platform's refusals all go through `validation` in `mod.rs` and `unsupported` in `encoder.rs`; `gpu@0`'s through `ensure` in `worker.mjs`.
A batch leaves the platform through a dozen C functions only (`dolly_gpu_open`, `_record`, `_batch`, `_wait`, `_read`, ... in `host/gpu/client.c`).

**What it would unlock.** A try in seconds in place of an image and a place in the queue, for every program that draws or computes: the engine, babel, tina,
Craft, Godot's drivers.

**Ways to do it.** The times are guesses.

1. *The real thing, natively* (no contract, no seed, no page change). A second `client.c` for Linux: the same dozen functions, sending each packet
   to a page in Chrome that runs the unchanged `host/gpu/worker.mjs`. A native build then links the platform as Dolly does. It refuses exactly
   what Dolly refuses, because the same platform, the same provider and Chrome itself answer. C programs, and Rust ones through the platform, need no other
   change; Mojo needs its Dolly path built for Linux. Not known: whether the platform's file builds outside wasm64 as it is, and how
   `worker.mjs` takes a packet that isn't in a kernel's memory. About a day. **This is the one I would build.**
2. *A checker of shaders alone* (none of the three). `node check-wgsl.mjs FILE...`: a bare page compiles them. It exists for the engine
   (`scratch-05/bare/compile.mjs`): its three worlds, 37 s with the browsers' starts. It finds what a shader alone does wrong, not 01's case or mine. An hour to make it general.
3. *A mode of the platform* (`WGPU_LIKE_DOLLY=1`): the native device with only the ten features, WebGPU's limits, and groups 1, 2 and 5 above
   refused. It finds mine, but it is a second list to keep in step, and it doesn't know Chrome's shader compiler.

Until then, for Rust: ask for no features and `Limits::default()` in the native build (that alone catches the five "all" cases above), give every
pipeline a layout, and let Chrome compile the shaders on a bare page before an image is built.

**What it wouldn't find.** The limits of a phone's card, and what its driver does wrong: the page runs on this PC's card. Firefox's own refusals: it has another
shader compiler, and none of the 46 cases has been tried in it; the same page opened in Firefox would answer. Speed and memory. What only a kernel in Wasm does to a program:
its threads, its files, its memory.

**How to know it's done.** The engine's case, 01's, and the ten above, each as a small program, fail natively within ten seconds with the words Dolly uses, and
the engine as it is now passes.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
