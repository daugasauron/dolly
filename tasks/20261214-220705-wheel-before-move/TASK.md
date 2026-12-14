# A wheel event does nothing until the pointer has moved once

- STATUS: OPEN
- PRIORITY: 250
- TAGS: bug,input,0.1.11

Seen by the home planner's test on 14 December: in a Dolly page, a wheel event over a program's
window has no effect unless a pointer move came first; the test now moves the pointer a pixel, as
a hand would. A person who scrolls right after the page opens, or after the pointer entered without
a move event, loses the scroll. Find where input@0 (host/input) or the program's toolkit needs a
position before it routes a wheel, and route the wheel at its own coordinates.

Done when: a wheel as the first pointer event scrolls, tested in both browsers.
