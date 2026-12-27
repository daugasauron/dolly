# gpu@0 has no texture format a phone has

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: gpu,phone,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** One pack of a game with textures compressed for desktops (BC) and phones (ETC2, ASTC), which
the program chooses from by the graphics card. `gpu@0` knows BC alone. Most phone chips have ETC2 and ASTC and no BC, so there a game's
textures are refused, and it has to carry them uncompressed: four times the memory of BC7 or ASTC 4x4, eight times that of BC1.

**Measured** (24 December). On edf841846 a texture of an ETC2 or ASTC format has no number in the interface to ask for. On the branch
`swarm/gpu-phone-textures` the test draws an ETC2, an ASTC 4x4 and an ASTC 8x8 block and reads their pixels back:

| Browser | ETC2 | ASTC | BC |
|---|---|---|---|
| Chrome 156, its software GPU | drawn | drawn | drawn |
| Chrome 156, RTX 5070 | refused, the card has none | refused | drawn |
| Firefox 162, RTX 5070 | refused | refused | drawn |

`node test/gpu-render-browser.mjs chromium` on that branch; the software run needs `--use-webgpu-adapter=swiftshader`. No phone was tried,
and that phones lack BC is from the formats' general support, not measured here. No difference of speed was measured.

**Where.** `host/gpu/worker.mjs:213` (the features asked for), `:248` (told to the program), `:849` and `:867` (sizes and refusal: BC
alone). The browsers have both as `texture-compression-etc2` and `texture-compression-astc`.

**What it would unlock.** Godot, Xonotic, and every ported game with textures on a phone at a quarter of the memory. The Abbey's pack
carries both families already (187 MB for the two).

**Ways to do it.** The branch: formats 63 to 100, two feature bits, no new record. The page's side alone, so no image is rebuilt; a
program that wants them (Godot's driver, in the branch) is. It adds to the versioned contract.

**How to know it's done.** The test above on the software GPU, and a phone that draws the Abbey from its ASTC half.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
