# A shared test wait counts three frames, and a busy PC can draw the picture in fewer

- STATUS: OPEN
- PRIORITY: 125
- TAGS: tests

## State

Found while the demos of the next version were made, on or after 24 December 2026.

## The finding

**Seen:** 26 December 06:08, in the pass, Firefox, load 47: `whitney by touch` waited 60 s for the third new frame while the finished
picture stood on the screen. Counted in six starts: 3 to 7 frames, 3 of them with the browser on two processors. cher draws two changes
in one when it gets to them late, which is right; the wait is wrong. That whitney's run came in two is inferred, not caught.

Whitney's own test now waits for the program's picture (34e41eb70). The shared wait `drawing` stands in other tests as before.

**Need:** each caller of `drawing` waits for what it wants to see (its colours, its words, its size), and the shared wait goes if nobody
needs it. A longer time limit is no mend.

**Done when:** no test waits for a number of frames, and each changed test is green ten times alone with the browser on two processors.
