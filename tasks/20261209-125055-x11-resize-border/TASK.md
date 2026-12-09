# X desktop: a window's resize border is too narrow to hit

- STATUS: OPEN
- PRIORITY: 260
- TAGS: x11,desktop,input,0.1.11

## State (9 December 2026)

Open. The owner, 9 December: "I have to aim too much to hit the 'resize window' arrows in X11, make
the hitbox bigger."

## Done when

- The zone where the pointer becomes a resize arrow and a drag resizes the window is wide enough to
  hit without aiming, on every edge and corner, in both browsers; measured in a test (the pointer a
  few pixels outside the old zone still resizes).
- Clicks inside the window and on its title bar act as before.
