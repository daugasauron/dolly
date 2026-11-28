# PhotoCraft's image build hung with its browser idle (round 019s)

- STATUS: OPEN
- PRIORITY: 150
- TAGS: bug,photocraft,rust,build,0.1.9

Round 019s (the second pass of the seed round, integrate/0.1.9j f1d8302b6, new seeds with
crt1's `dolly_heap_break`) built every image but PhotoCraft by 05:28 on 29 November. PhotoCraft's
build (started 03:52) printed Cargo's `Compiling photocraft-tablet ... thiserror-impl, quick-error`
and nothing more; at 08:32 its build browser's renderer took 2 ticks of CPU in 10 s. The first
pass (019r) had built it. Its build was stopped at 08:33 and the round restarted from images
(dolly-round-019s2). Log: work/capture/build/round-019s-images-hang.log.

## Done when

The cause is known, or PhotoCraft builds in the restarted round and the hang does not recur in
the next full rebuild; the image builder ends a build whose page stays idle, rather than waiting.
