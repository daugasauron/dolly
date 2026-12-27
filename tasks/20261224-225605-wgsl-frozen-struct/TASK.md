# Mojo's WGSL names a frozen struct it never declares

- STATUS: CLOSED
- PRIORITY: 290
- TAGS: mojo,gpu,bug,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

- **What stopped it:** the ray's walk of `gravity` kept what it met in one struct of three (`Hit`: Float32, Int32, Int32) over a loop. Two builds and two places in the queue ended in `gpu@0: Invalid argument`; the page's console had `9542:7 unresolved value 'v3581'`, `v3581 = v3580;`. In the built program's eight shaders one uses four such names: v3580, v3581, v5057, v5058; declared are `v3580_0`, `_1`, `_2`.
- **Where:** `demos/mojo/target/patches/compiler.patch`, `WGSLKernel::instruction`: `isa<FreezeInst>` does `assign(use(operand))`, one name, where `select` beside it goes over `leafCount`.
- **Way:** the same loop over the leaves for `freeze`. It needs Mojo's compiler package anew. Until then: keep the parts in variables of their own.
- **How to know it's done:** a kernel with a `freeze` of a struct compiles in Chrome; `scratch-10/gravity/names.py SNAPSHOT` finds such names in a built image without a browser.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
