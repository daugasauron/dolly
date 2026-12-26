# aretha.h leaves out the mouse's button, and four small cases of a window's files are not handled

- STATUS: CLOSED
- PRIORITY: 110
- TAGS: audit,aretha,display,parked

## State
Found by reading, 24 December 2026, at main e9130c6ac (the code is 069e5a4c0's). Not run. Nothing is changed. The same on round/0.1.12.

## The finding
`host/aretha/aretha.h` calls itself "the one definition" of the protocol.
1. **The button.** It gives a POINTER's flags as PRIMARY alone (the POINTER row and "A POINTER's flags: the mouse, or the
   first contact down"). The managers forward input@0's record, whose flags hold the button in bits 8 and up
   (`host/input/input.h:26-27`), and programs need it: `demos/whitney/imgui/imgui_impl_whitney.cpp:147` reads
   `flags >> 8`. A manager written from the header would send every click as button 0. `docs/display.md` lacks it too.
2. **The asserts.** `host/aretha/kernel.c:23-26` proves that the types equal input@0's, but not MOTION and CAPTURE.
3. **The numbers by hand.** `demos/ladybird/ui/BrowserWindow.cpp:31`, `demos/craft/platform/winit/event.rs:49-54`,
   `imgui_impl_whitney.cpp` (cases 1, 2, 4, 6, 7, 12, 64) and `demos/tina/tina/windows.mojo:18-40`. Rust and Mojo have to; the two
   C++ files could include the header.
4. **A long title.** A title is cut at 255 bytes, perhaps inside a UTF-8 character (`kernel.c:181-185`), and a line over 511
   bytes is EINVAL (`:226-229`). So the same title is cut at 300 bytes and refused at 600, and `tina_window_open` then opens no
   window (`demos/tina/tina.c:35`). A newline in it starts a second command.
5. **No room for the new size.** `resize` empties the frame file, then grows it (`kernel.c:165`). If the growth fails the window
   keeps its old size with an empty file.
6. **A lost CLOSE.** When a space's manager goes, each window is told CLOSE without waiting (`kernel.c:446-448`). A window whose
   pipe is full never hears it. Rare: its program has stopped reading.

## Ways to reconcile
1. Recommended: 1 and 2 at once (a constant for the button's shift, two asserts, a line in `docs/display.md`); 4 to 6 with the next
   change of `kernel.c`: cut at a character and accept any length, grow before shrinking or restore the old size.
   The header is in the package `libdolly-aretha`, so it rebuilds tina and what is built on it; `kernel.c` rebuilds every image. So
   it waits for a round.
2. The header alone, without the kernel's part.

## Done when
The header says where the button is, the asserts cover every shared type, and a title of 600 bytes opens a window.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
