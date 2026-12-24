# The unlock round: as close to native as the browser allows, then the good demos moved onto it

- STATUS: OPEN
- PRIORITY: 400
- TAGS: core,gpu,performance,unlock

## The owner's words, 25 December 2026

"I like this. Go ahead. There must be other stuff as well? I want to unlock the maximum amount of hardware to be as close to native as possible."
"Ok, organize the round that unlocks optimizations such that the next round can have better performance. Complete the high importance tasks in this round
as well but don't make it take too long, I want to have shorter iterations going forward. Keep the swarm running, and use 5 agents for the round upgrade.
One things are upgraded, migrate the good demos to it."

This answered the proposal of the same morning, so it also decides:
- programs see the host's true processor count, everywhere, with no fixed four (20261224-020031-processors), with a mended `sched_yield`. The owner, 05:26:
  "Btw yes the sstem should be able to see how many processors the host has not hardcode to 4." So the exception for small devices is dropped too;
- order: the graphics module (page side), Mojo's printer, one core round;
- the ban on mending the system from the swarm is lifted for this round's five agents, and for them alone.

## The demos, in the owner's words

| Demo | What was said |
| --- | --- |
| A world made of twenty lines of C | "I wnat to make this look more detailed and get some focus" |
| A house of windows over the sea | "this is great, but the controls are weird, I want a complete OS like environment from this one, that can launch other programs as well (through amy?). Be more creative" |
| A city built from the code that holds it up | "absolutely great I love it" |
| Six worlds to walk through | "it's good but I want you to push the details of the graphics a lot more" |
| Every line Dolly ever had | "I like the concept but presentation is bad" |
| Every byte of this computer | "this one is great !!" |
| Git being compiled, as a city | "this is cool" |
| new: an office | "you're in an office, and you can break anything, and choose different tools to do so" |
| new: dominoes | "one that's like elaborate dominoes" |

"Also push the limits more and be more creative..."

## The shape of the round (coordinator, 25 December, from R4's measurements of rounds' logs)

- A whole catalog takes 6.3 to 6.8 hours because of its 370 images, not because of waiting. The images under the good demos are 109; without Ladybird 76.
- Wave 1: those 76, the core's suites and the graphics tests; calculated 1.85 hours with the processors to itself. Then the demos start to move.
- Wave 2: Ladybird and what stands on it, on the same commit; the house of windows moves after it. The rest of the catalog when it is needed.
- The kernel's seed is pinned before the images (about 2 minutes), so nothing is built twice. The C compiler stays, unless the core's changes need a new one.

## State of the round (R4, 25 December, 06:15, branch round/unlock)

- In: round/core with round/gpu (449005a20), round/fewer, the round's scripts, C, Rust and Go seeds restamped (the process contract only adds). All 512 source tests pass. Nothing of round/core has run in a browser yet.
- Waiting: round/mojo (the printer), round/speed (OpenBLAS with locks, NumPy on it, SciPy; SIMD per package), round/amy-gui (built by the core's zig; its build and window test are queued).
- The order: the 97 images of `config/round-images.txt` that do not stand on the Mojo compiler, then round/mojo, then the twelve that do. Calculated 1.85 hours if round/mojo is in from the start, 2.2 if it comes between.

## Done when

The round has passed on its branch, the measurements of `/hardware` before and after stand here, and the demos above run on the new images.
