# Mojo's kernels are made one after the other, each at its first launch

- STATUS: CLOSED
- PRIORITY: 210
- TAGS: mojo,gpu,performance,unlock

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

Seen 25 December, /world/ of `serve-10-world3` in Chrome 1600x900 with no cache of shaders (`scratch-10/land/start.sh`, load 37): the first
picture came 12.0 s after opening. 2.6 s are the page and its packs, 8.4 s eleven kernels, one after the other: the runtime in
`demos/mojo/Dollyfile-max` makes a kernel's pipeline when it is first launched (`pipeline_for`), and the launch in the same batch needs it, so
the page's worker waits for each. `host/gpu/worker.mjs` makes all pipelines of a batch side by side where nothing in between uses one.

While it waits no program's picture is shown: the worker does all programs' batches in one line.

What was done outside the runtime: `demos/sweep/plain.c` now writes values that never vary as `let`. The largest kernel's text is read in 0.14 to
0.4 s instead of 1.8 to 2.8 s.

What the runtime could do: make a kernel's pipeline when it is loaded (`AsyncRT_DeviceContext_loadFunction`), or a call that makes several
ahead of use, so that they compile side by side. How much that saves is not measured; at best the sum becomes the longest one.

## Closed, 25 December: side by side gains next to nothing

`/world/`'s eleven texts in a bare page on the card, no shader cache, three runs each, medians: Chrome 6.6 s one by one, 6.4 side by side; Firefox 5.2 and 3.9, the runs
overlapping. One kernel of 543 KB takes 4.3 to 5.1 s of it alone. Mojo's `enqueue_function` loads a kernel at the launch itself, so a pipeline could not be made earlier
either.

What helps is `let` for a value assigned once: all eleven 3.0 to 3.8 s instead of 6.3 to 6.7, the large one 1.7 to 2.1 instead of 4.3 to 4.4 (Chrome, 4 and 3 runs in
turns, load 86). Mojo's printer prints it since 566855d5b, in `round/unlock`; the demos gain it when they are built with that Mojo.
