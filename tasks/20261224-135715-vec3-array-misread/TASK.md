# On the NVIDIA card an element of a constant `vec3f` array is misread inside a function

- STATUS: OPEN
- PRIORITY: 230
- TAGS: gpu,correctness,shaders,unlock

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** The candle pyramid keeps its round parts in a `const array<vec3f, 19>`. In the browser on the card base, floors and posts stood wrong; natively (no card) and in the shader check with SwiftShader nothing showed.

**Measured** (24 December, 13:42 to 13:55, GeForce RTX 5070, driver 580.196.07, Chrome 156 on Vulkan). It happens in a plain page without Dolly. The smallest shader I found:

    @group(0) @binding(0) var<storage, read_write> out: array<f32>;
    const A = array<vec3f, 3>(vec3f(-5.0, 6.0, 1.0), vec3f(-4.3, 5.4, 1.5), vec3f(-3.6, 4.8, 2.0));
    fn f(d: vec3f, i: i32) -> f32 { let c = A[i]; return dot(c.xy, d.xy); }
    @compute @workgroup_size(1) fn main() { let d = normalize(vec3f(7.0, 66.0, -20.0)); for (var i = 0; i < 3; i++) { out[i] = f(d, i); } }

It should give 5.208 4.707 4.207 and gives 0.4472 0.994 1.541. That is x * d.x + z * d.y. The other results fit the same rule: x is right, y and z are read one float too late, z from the next element's x.

| Form, 5 elements where not said | On the card |
| --- | --- |
| `dot(c.xy, d.xy)`, 2, 3, 4, 5, 8, 19 elements | wrong |
| `c.x * d.x + c.y * d.y`, `dot(c, d)`, `dot(c.yz, d.xy)`, `length(c.xy)` | wrong |
| `d` written out instead of `normalize` | wrong |
| the array as `var<private>`, or as `let` inside the function | wrong |
| `c.y` alone | right |
| `array<vec4f>` | right |
| similar reckoning written straight into `main`'s loop, without a function (2 to 32 elements) | right |
| the pyramid's numbers in a storage buffer | right |

SwiftShader in the same Chrome: all sixteen lines of that test right. Each line ran once.

**Not known.** Whether Chrome's translation or the driver does it; other cards, drivers, Firefox; a loop inside the function instead of an index handed in.

**Where.** `demos/candle-pyramid/scene.hpp` before and after `aebc4a788` on `swarm/candle-pyramid`. The test: `work/swarm/scratch-03/wgsl/array8.mjs`; on the card `work/swarm/playcard bash work/swarm/scratch-03/wgsl/array8.sh`, in SwiftShader `work/swarm/box node work/swarm/scratch-03/wgsl/array8.mjs soft`.

**What it would unlock.** Tables in shaders without a trap nobody sees before the card does.

**Ways to do it**
1. Write such tables as `array<vec4f, N>`, or put them in a buffer. Costs nothing.
2. A line about it where Dolly tells people how to write shaders, and a search for `array<vec3f` in the demos' shaders.
3. Look at a demo's shader on the real card before its image is built: `scratch-03/wgsl/card.mjs` does this in a few seconds from a WGSL file and two dumped buffers.

**How to know it's done.** `array8.mjs` gives "right" on every line on the card, or no shader in the demos reads a constant `vec3f` array at a running index.
