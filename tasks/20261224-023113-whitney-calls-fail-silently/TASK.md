# Drawing an image that does not exist ends a whitney program, and other small faults of the Mojo stack

- STATUS: CLOSED
- PRIORITY: 170
- TAGS: audit,whitney,aretha,tina,parked

## State
Found by reading, 24 December 2026, at main f238e231c (code as 069e5a4c0; the same on round/0.1.12). Nothing is changed.

**Seen** for 1, 24 December, natively on the PC, on the CPU, with the tree's own Mojo and C and a stand-in for the window's files (`work/swarm/audit/scratch-A5/show`: `sh build.sh [TREE]`, then `sh run.sh dead NUMBER`). Worse than the first reading, which said only "silent": a blit of image -1 or 99 ends the program ("index -1 is out of bounds", exit 132), one of a released image too (exit 139; in WebAssembly it may read other pixels instead). 2 to 5 were read, not run.

## The finding
1. `whitney_blit` and `whitney_triangles` (`demos/whitney/abi.mojo:191-215`) take any image number. `_live_image` (:146) guards resize, release and rows, not these. A -1 from a failed `whitney_image`, or a released number, goes to
   `compositor.mojo:370-388`, which uses it as an index into its lists at the present. A program whose image could not be made and who drew all the same is gone. ImGui's backend does not look at `whitney_image`'s -1 either.
2. Both calls and `whitney_fill` return nothing, so a program cannot learn of a mistake.
3. `demos/whitney/imgui/main.cpp` draws and presents its whole window at each FRAME, also when nothing moved: against the stack's own rule that an unchanged frame costs nothing, and it is the example people copy.
4. `demos/aretha/aretha/compositor.mojo:350`: every triangle of the frame is uploaded, also those outside the damage.
5. `write_file` in tina's device (`demos/tina/tina/device.mojo:99-109`) does not look at what `pread` answers: after a short or failed read the rows stay as they were on the CPU and turn black on the GPU.

What holds: device code is in tina alone (aretha, whitney, cher and the swarm's Mojo programs name no DeviceContext), and no list grows from frame to frame.

## Ways to reconcile
Recommended: 1 with the check that is there, a draw of a dead image being none, and one sentence in `whitney.h`; 3 by drawing after input and while ImGui has something moving. 4 and 5 when next in those files. Rebuilds whitney and what links it.

## Done when
A program that blits image -1 and image 99 still presents its other draws, and `imgui-whitney` left alone presents nothing for ten seconds.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
