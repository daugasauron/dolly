# When the browser takes the graphics device away, cher ends

- STATUS: CLOSED
- PRIORITY: 250
- TAGS: cher,gpu,phone,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

(R2, 25 December 2026)

**What happens.** A browser may take the graphics device ("GPU device lost") from a page at any time; phones do it to a page in the background. gpu@0 then answers
"No such device". cher is written in Mojo, does not catch that, and ends. Until now that was the end of the desktop: "Dolly: cher has ended.", "Press Enter for the
recovery Slop shell."

**How often.** On the card: one start in 16, at high load, that never showed a picture; the page had asked for a second device just after "ready". What cher said was not
recorded, so a lost device is the likely reason, not a shown one. In headless Chrome without a card: every start, a few seconds in.

**Why headless Chrome always loses it.** Not a watchdog and not the slow kernel: cher7 loses it with Chrome's watchdog switched off too. Chrome's log says "Could not find
SharedImageBackingFactory ... WebgpuSwapChainTexture" and "Unable to create shared image": without a card it cannot make the canvas's picture, and it destroys the device at
the second or third frame. With cher's frames sent to an ordinary texture instead of the canvas, the device stayed until I destroyed it myself (6 runs). So this says
nothing about a weak phone. Whether the one start on the card had the same cause is not known.

**What survives** (cher8, headless Chrome, device destroyed on purpose):

| | |
| --- | --- |
| the programs | run on: terminal, its shell and the bar are in /proc/processes after cher's end |
| their windows | live in the kernel, and a new cher is told of all of them |
| the bar, drawn without the device | back in the new cher as it was |
| the terminal, drawn on the device | its window comes back black, for its picture was in a buffer of the lost device; at its next drawing the terminal ends too, and its shell with it |
| a GTK program | not tried, none was in the image. It draws without the device, so it should do as the bar does |

**Mended now**, `next/cher-again` (from `next/cher`): the session starts cher again, at most three times in a minute, then the recovery shell as before. Tried with
cher8's image and the session's own lines: a new picture 3.4 and 4.1 s after the loss when the page is touched (load 58), 13 s when nobody does anything, since an idle cher
meets the loss only at its next drawing. The desktop is then empty but for windows drawn without the device.

**Left, a task:** the terminal and other whitney programs keep their text and state in ordinary memory; what they lose is their pictures on the device. One place could make
those anew for all of them: `whitney/window.mojo` with aretha's `Compositor` (screen, images, the font's sheet). The same place would let cher itself go on without ending.
Not small: images made once are gone from the program's side too, so each needs to be given again.

**Other programs of ours:** the coordinator says that gorge and the hedger start anew by themselves. I did not try it, and a search of their
sources (tree-02b, tree-05) for a lost device found nothing, nor does gorge's session start it again.

**Which hold a device of their own** (from their sources, none tried with a lost one): the managers (cher, phone-shell, solo); every whitney program (the terminal, adele, enya,
Ladybird's frontend, ImGui programs); dh-fit; and those that use gpu@0 without whitney: Blender, Godot, Xonotic, 0 A.D., PhotoCraft, the gpui programs, llama.cpp. Gorge and the
hedger's window were not tried either.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
