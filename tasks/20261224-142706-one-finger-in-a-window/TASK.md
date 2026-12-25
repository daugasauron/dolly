# A window in cher gets one finger, never two

- STATUS: OPEN
- PRIORITY: 190
- TAGS: phone,cher,input,unlock

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

**Written on `round/speed`, 25 December** (way 1; c2649afc2, cbd20b665): cher and the phone shell pass each further finger to the window it went down
in, as a contact of its own that is not primary, until it lifts, whichever lifts first and whatever is in front by then. tina's plain read leaves further
fingers out, so a program that knows one pointer sees what it saw; `tina_window_read_contacts` gives them all. `cher-touch-browser.mjs` and
`phone-shell-browser.mjs` passed in Chrome and Firefox, with pointer events the tests send themselves. SDL2 makes its
own fingers of them in a window as on the page, unless a program sets `SDL_DOLLY_TOUCH` to 0 (the X server does); `sdl-cher-browser.mjs` passed in both.
In a game that holds the pointer, a finger's drag turns the view by its own way: ClassiCube, which knows only the mouse, played with a tap, a drag and two
fingers on the phone's page, in a window and alone, in both (25 December). Not played with fingers in a window: Xonotic, 0 A.D., Seven Kingdoms.
**Open:** a real phone; zoom and turn in the demos named below.

**Seen on the way, by reading, not run:** when a program takes the page over from cher (`covered` in `cher.mojo`) while a finger is down, touch@0
drops that finger without an end, and cher's `Finger` keeps its number; every later finger would then be a further one, and taps on the bar would do
nothing. Older than this change. A new `Finger()` when the page comes back would end it.

## The finding

**What was to be done, and what stopped it.** On a phone, one finger was to draw icing on the gingerbread house and two to turn it; on the candle
pyramid two were to slant the blades. The second finger never reached the program.

**Measured.** 24 December, 14:14 to 14:15, Chrome's phone emulation at 390x844 and 844x390, scale 3, two touches sent together by CDP
(`Input.dispatchTouchEvent`), one run each: the house did not turn and the blades did not slant, in either position. The same programs given two
contacts natively did both. One finger worked throughout. Not tried on a phone. How late a finger arrives was not measured.

**Where.** `demos/cher/cher.mojo`: `struct Finger` ("the finger followed, one at a time"), and `touched`, which drops every record whose id is not the
followed one's. The window's record has room for it already: `as_pointer` writes the contact's number into `a`, and `demos/bench/bench.hpp` hands
it on as `touch(id, ...)`. touch@0 itself gives all fingers. The closed task 20261221-212104-touch-lease-over-cher is another matter: there a
program takes touch@0 whole.

**What it would unlock.** Zoom and turn with two fingers in every window; a piano or the jumping jack's strings with several; two people at one tablet.

**Ways to do it.**
1. cher follows its own gestures with the first finger as now, and passes further fingers that go down in the same window as the first as contacts of
   their own, not primary. Programs that know one pointer ignore what isn't primary. A change of cher alone; no core.
2. The program takes touch@0 itself. Then it gets the page's pixels, not its window's, and cher's own gestures stop meanwhile.

The first is the smaller for programs. Each program on whitney must be looked at once: does it take a second contact for a second click?

**Gone round.** One finger does it all: pulling beside the house turns it; on the pyramid sideways turns, up or down slants.

**How to know it's done.** A test of cher's sends two touches into one window: the program sees two contacts, each with its down, moves and up, and a
finger lifted first leaves the other going. `phone-shell-browser.mjs` still passes.

**Also from** 20261224-021913-second-finger-lost-in-windows, closed as the same thing: the phone shell drops a further finger too
(`demos/cher/shell.mojo:263`, `:276`), and SDL's window half hands a window's pointer record to the mouse path (`SDL_dollyvideo.c:529-533`), so a program
on SDL needs `SDL_SendTouch` for a contact that is not 0. It is done when the program `fingers` shows two contacts in a window under the phone shell too.
In `/winnable/` nobody can jump while running for the same reason.
