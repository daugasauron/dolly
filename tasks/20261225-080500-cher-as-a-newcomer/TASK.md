# cher used by somebody new: find, fetch and open programs in it, tiles, one leader

- STATUS: OPEN
- PRIORITY: 210
- TAGS: cher,enya,amy,owner

The owner, 25 December 2026 (20261225-074124-next-version): "Improve cher, amy in cher etc."; the anchor
is Neovim: tiles, one leader, hints, flat, quick first.

## State (25 December 2026, branch next/cher)
Built on the images that were there (`swarm/cher-try`). **cher6** (of b00a5c186) is what the owner's link shows since 13:41: the tests of
enya, cher, cher by touch, adele and the terminal passed once each in Chrome and Firefox; played once at 1600x900, 1098x650 and
an emulated phone of 390x844 in Chrome on the card, all checks passed. What the copies since cher3 changed:
- A program that takes the page (Blender, the Godot editor) opens: cher starts each as its own child, and enya has cher start them.
  `COMMAND &` had left the program without a parent, and the display lets only a descendant of the page's holder take it (EBUSY).
  cher draws its whole screen again when the program ends.
- After the last byte the bar and the empty workspace say "unpacking", then "starting NAME, 12 s", until the program's window is
  there (an X program's own, not the X server's). One that ends badly before its window shows what it said, however long it took.
- The first screen: the bar and a line of text come before the terminal. Every workspace has the one dark ground, as has a window
  that has not drawn; a window that cannot be halved keeps its tile and the newcomer halves another; a window of one size is scaled
  into its tile (20261225-114800-cher-scales-a-window-of-one-size).
- enya's `amy env` no longer overwrites the person's PATH; names that opened a bare prompt from an address have something to do.
- `fetching NAME` has no number until one moves: an install says nothing while it downloads
  (20261225-105234-install-says-nothing-while-it-downloads, for the next core round).
**cher11** (of 84a2dcfed) is the copy after it: x-dialog, the tests of cher, cher by touch, enya, adele and the terminal passed once each in both
browsers; Godot's editor, Mousepad's question and Blender's words were seen in Chrome at 1600x900. Godot's project window comes 15 to 50 s after
Enter, the editor 51 to 76 s after Edit. What it has that cher6 has not:
- Before a program takes the page: "takes the whole page until you quit it", for Blender also how long it is dark and that Ctrl+Q ends it.
- Padu's line (it is a workspace for coding agents, not a database tool); pictures for Padu, Files and Terminal; "3d" finds Blender.
- An X program's window has its program's name from the start.
- Keys typed before the first window are that window's; cher had thrown them away.
- A phone on its side: the bar says "tap menu" where a finger points, and is a finger high; a finger's drag scrolls the terminal at any
  width, and held still first it selects.
- Closing an X program's window asks the program first (WM_DELETE_WINDOW): Mousepad's question about unsaved text appears, Escape goes back.
  A second close, a second or more after the first and with nothing pressed between, ends the program all the same. Whole desktops and terminals with an editor inside do not ask yet
  (`demos/x11/xsdl/sdl.c`; `demos/cher/test/x-dialog-browser.mjs`).
- `demos/x11/x-focus.c` decides who has the keys among an X server's windows, by a table of rules with a native case each
  (`demos/x11/test/x-focus.c`): a window that opens alone gets the whole screen, a closed one's keys go back to who had them.
- Godot is an X window of cher's: finder, project manager, editor, and back. A window closed before its X server listens ends with it.
After cher11, on `next/cher-after` (d5c9d30be and 72a1bff9a go into this version): a finger's drag along a row in the terminal selects
nothing, one held still first selects, a tap clears (`demos/mojo-terminal/test/terminal-touch-browser.mjs`, green in both browsers); a tap
between two of the menu's tiles leaves it open; "starting NAME" stays until the program has drawn. The last two are not run in a browser yet.
Open, for the version after:
- A program that hangs in a window of cher's own has no end by closing: cher only asks again.
- Upright, with a second workspace, a finger's press reaches its window after half a second at rest (462746f33), so selecting in
  the terminal takes a hold of about a second there: cher's half and then the terminal's own.
- cher and solo show no frame until their first program has drawn, or 3 s have passed (the coordinator's decision): the front page
  takes a demo's picture away at the first frame, and in Rise that was the bar over black for some 3 s. Where cher has words of
  its own to show at once (its session's first screen), they must not come later for it.
- The terminal's test now and then loses the first typed line, on older images too (1 of 6 runs).
Open: Blender takes the whole page, with no way back but to quit it (Escape, then Ctrl+Q). Blender in an X window of cher keeps the leader and the
workspaces (one run); `demos/dolly-window` is to give both a window without the X server. System Monitor and ImGui's example were too
small to read on a phone: written, they take the scale cher tells with a window's size (whitney's ImGui backend, checked natively; SDL's
`SDL_GetDisplayDPI` in a window of cher's and System Monitor's lengths, never compiled). SDL's part rebuilds what is built on `sdl2-x11`.
Open: an X program's window is black until it draws (donna some 20 s). Open: Ladybird cannot reach slopshare.dev on this PC, cause unknown; the page's line that names the GPU lies over the panel's
corner for ten seconds; what cher spends its first second on.
Decided: the first start is the terminal alone, its first two lines naming the keys. enya had opened by itself a second later,
over whatever was being typed. Where the page's address names a program (`/tmp/opened-with`), that opens alone, the terminal after it.

## What somebody new meets
The image `cher` as released, Chrome on the card, 1600x900 and an emulated phone of 390x844, 25 December, 07:48
to 08:06, pictures looked at one by one.

| | what happens | now on the branch |
| --- | --- | --- |
| First screen | a dark page with a prompt and, small, `1 2 3`. Nothing says that there is a key, a menu or a program | the bar says `` press ` for the menu`` (a phone's: `tap menu`) until the leader has been used once, and a press on it opens the menu; the terminal's first two lines name the keys. An empty workspace says the same in its middle |
| Finding the keys | only by the README. The panel, once open, covers the top left of the terminal, where the prompt is | in the bar; the panel is a band at the bottom |
| Starting a program | the launcher knows five: "calc" and Enter close it without a word, though amy has a calculator | everything amy has is found, by name or by what it is, with its size; Enter fetches and opens it |
| Packages | a second window of another kind: typing a name there presses its one-letter keys (a, c, u) and changes the list; 316 rows, libraries among them; no size | one place for both, typing only searches, programs before libraries |
| After an install | from the terminal it ends in 12 lines about files and no word on how to start it. The launcher lists Galculator then; Enter on it does nothing and says nothing (it has no display to open on) | it opens, an X program in an X server's window |
| An install that fails | "publishes no such package", in a terminal alone | in the row, in words, and Enter tries again; a program that ends at once shows what it said in a terminal |
| A second window | opens over the whole of the first: nothing shows that there are two | they share the screen; the one before keeps the left half |
| Between windows | `` ` c Tab``: three keys, the group stays open over the window until the leader again | `` ` h j k l`` or the arrows, or a click |
| Closing | `` ` c q``; a window alone has no bar and no cross | `` ` q``, and a cross in the bar where the window has none |
| Which window am I in | nowhere where it is alone | its title is in the bar |
| Workspaces 2 and 3 | Ladybird, which cannot load its page here ("Unable to connect"), and a library's example | the bar names what waits there, `2 Ladybird`, `3 imgui`: fetched (66 MB and 1) and started when the workspace is first shown, which says `Ladybird is fetched and opens here: 12 of 66 MB`, a line filling under it, until then. Installed, it was 194 of the image's 272 MB unpacked, and the first frame waits for all of it: 3.1 to 4.8 s, three starts at load 50 to 58 (measured by agent R2) |
| Phone: the bar | 24 device pixels, 8 of the phone's: unreadable | at the screen's scale, 44 of its pixels, a finger's height |
| Phone: the keys | tiles for halves and the centre, useless there; "fullscreen or window" runs into the next tile | only what a finger needs: find, terminal, files, close, whole screen, next, move, workspaces |
| Copying | a drag marks, and the page takes it; nothing says so | the bar says `clipboard: 12 letters` for three seconds |

Not a fault of cher's: a program with no icon of its own has none in the list; amy knows no sizes, so enya
shows them only for programs in cher's list (`needs/03-packages-dont-say-their-weight.md`).

## Decisions
- **Few keys at each step.** The owner, 17 December: "All shortcuts should be from the leader, then drill down", little in
  the panel at each step. So the first step holds what is used all the time (find, terminal, files, close, whole screen,
  next window, the window left, below, above, right) and two groups: size and place, workspaces.
- **Ladybird stays on workspace 2 and Dear ImGui's example on 3**, as the owner asked on 17 December
  (20261217-003905-cher-ladybird), but each is fetched and started when its workspace is first shown (the keys
  file's `start WORKSPACE NAME COMMAND`), so that the first start does not wait for them. Where the packages cannot
  be reached the workspace says that it did not open, and coming back tries again.
- **enya calls amy.** amy, the command, is what installs and removes, here as everywhere; enya is the window that
  asks it. One of them installs, not both.
- **One finder, not two.** enya takes over amy's window for cher, in Mojo on whitney; `amy-gui` (Zig, ImGui)
  stays the X desktop's. enya installs nothing itself: `/usr/share/enya/start` runs amy, writes what it says to
  `/tmp/enya/NAME`, and opens the program at the end, so an install outlives the window, and the bar shows it.
- **`windows tiled` is the keys file's setting**, cher's own default; the landing and the workspace, which have
  `windows full` or place windows themselves, are as before. `align left` and the others move a tile to that whole
  side, as Neovim's Control-W H does, so `cherctl open --beside` needs no change.
- A phone shares nothing: each window is the screen, as before.

## Tests
- `demos/cher/test/cher-tiles.mojo` (native): sharing, focus by direction, a side, over the rest, floating, a
  title dragged onto another window, the edge between two, put away and shown again, another workspace.
- `demos/cher/test/cher-desk.mojo` (native) passes unchanged.
- `cher-tiles.mojo` also: what waits on a workspace, started once, tried again, opened elsewhere before.
- `cher-tiles.mojo` also: keys typed before the first window.
- `demos/enya/test/enya-browser.mjs`: a program that takes the page, from enya, a shell, `&` and `cherctl open`, and cher whole after it.
- `demos/enya/test/face.mojo` (native): what amy's lines mean, what queries find, pictures of the window.

## Done when
A person who has never seen cher starts a program that is not there, with the keyboard alone and with one
finger, without reading anything outside the screen; the browser tests pass in both browsers; the owner has
seen it.

## The next cher, seen in a browser (25 December, `next/cher-later`)

On a phone (390x844, Chrome on the card, one play): the first picture has the bar and the terminal together, "cher starts..." stays until
then; the terminal's first line is "Tap menu, above: there are the programs."; Mousepad's window says "mousepad starts" on the ground's
colour until it has drawn. cher-touch, cher, early-keys and sdl-cher are green in both browsers, one or two runs each; sdl-cher with the
change of 1afdb98b0 to the test, which this branch does not have.

## The guide and the finder (26 December, `next/cher-amy`)

The version of 26 December has cher and enya without five later fixes (7d50ea355), because one of them made the finder
name a package when a line began with its example's first word ("echo typed" no longer ran). This branch has the five,
the mend of that one, and the guide's mended examples (`fix/amy-guide-list` a4d50fd96, read for the version).

- **Merging:** 7d50ea355 takes the five back and is an ancestor of the version. The merge here restored `bar.c`,
  `enya.mojo`, `finder.mojo` and `start` by hand. Merge this branch, not a commit of it, or the five are lost again.
  The pins of cher's and enya's `source.tar` are to be renewed by staging before a build.
- **Seen on the version's cher** (Chrome, PC and phone's shape): the finder, its four lists, a fetch, a stop. `amy-guide`
  without a word ended in awk's syntax error, which no test ran; mended for the version, and `guide-browser` runs it.
- **Examples:** each of the 104 rows that had one was tried once in Chrome, partly on images of 22 December; lz4, mojo and zig have a new line,
  git-http none (github.com sends no CORS headers), whitney's runs only where aretha@0 is. Not run in Firefox.
  Only looked up, never run: less, curl, secretenv, nvim, dte, vi, tmux, npm, pi-llm.
- **Open:** the mend of the finder in a browser, on a build of this branch; a window that was narrowed and is not
  in front shows its title's buttons twice; "jq . a.json" in the finder finds jq and does not run the line.

## The list as somebody new reads it (26 December, 04:24)

The finder's four lists were drawn natively at 780x560 and 390x700 and read as if for the first time. Clear at once: names, what each is
for, its size, what Enter does. Not clear, and changed:

- That there is more than programs: the first terminal's words name tools, languages and libraries now, and in a wide window each list
  has its number (of the packages this site offers, counted from the same guide). A narrow one has no room for the numbers.
- What the line under the list is: it begins with `try`.
- How to try it: once fetched, the example had to be remembered or copied. It is in the terminal's history now (the up arrow, then
  Enter) and runs in `/tmp`, because some examples write files called `a.c`.

Left: a library's example is only a header and a compiler's line; seven tools have no example (speech-to-text, for one).

## A sideways pull belongs to the program (26 December, `next/cher-amy`)

Task on main: `tasks/20261226-030435-a-sideways-pull-is-taken-for-a-swipe`. The change is commit a6e5c8b9c.

On a phone's narrow screen with two workspaces cher took a program's quick sideways pull (a slider, a marked text)
for the swipe between workspaces, and held every press in a window back until it had moved 8 CSS pixels, lifted or
rested half a second. Found by agents R2 (in rise) and 01 (in the source).

A swipe now begins only on the bar, or where there is no window. A press in a window reaches its program at once.
A finger on the bar: sideways it is the swipe, half a second at rest the keys, a tap a tap; low on a bar at the
bottom, up is the keys. That also mends taps in the lowest 40 pixels of a bar at the bottom, which did nothing.
A finger pulled along the bar with no workspace to go to, or off it, presses nothing and opens no keys.
Price: nobody changes workspace any more by swiping across a program.

State: written, its types checked with the PC's mojo (Dolly's two device calls stubbed). The native desk test
(`cher-desk.mojo`) passed once, run by 01 on a6e5c8b9c with its changes to that test; it does not cover `cher.mojo`,
where the fingers on the bar are. Not built as an image, no browser run; the landing's window test swipes on the bar now. `demos/cher/test/cher-touch-browser.mjs` has the new cases: the pull in a window, the swipe along the bar
at the top and at the bottom, the tap and the swipe up low on it.

## The menu's word and a black X window, the second mend (26 December, 06:10, `next/cher-amy`)

The first mend (4c3d3fe5d) kept the place of the menu as wide as before, but the word itself still moved once the leader had been
used: by finger to the middle of its place, by mouse far to the left with every workspace number after it. And cher took an X
server's opaque black for a picture, so the words "mousepad starts" ended when the program had opened its window, not when it had drawn.

- The bar: "menu" and the numbers stand still. By finger only "tap" goes; by mouse the sentence stands after the numbers and goes there.
  While a finger is down on the bar it draws nothing new, and a tap counts for what lay where it began.
- A window whose picture is black all over has not drawn: cher shows its ground there, for an X program that enya opens with "NAME starts",
  until the first pixel that is not black. The bar's "opening NAME, 3 s" ends then too, and says "NAME is open" not before.
- Price: a program whose first picture is meant to be black shows cher's dark ground until something else is on it.
- Tests: `cher-touch-browser.mjs` measures where the word ends before and after, `x-dialog-browser.mjs` counts black pixels while Mousepad
  starts, `cher-desk.mojo` and `cher-tiles.mojo` have the native cases.

State (26 December, 08:00): built once (72f8eedb0). `cher-touch`, `x-dialog`, `enya`, `cher` and `early-keys` passed once each in Chrome and
Firefox. Played on it in Chrome: the word and the numbers stand still, by mouse and by finger. But Mousepad opened from enya had a window named "X" that said
nothing until it drew, by mouse and on the phone's shape: the change had taken `CHER_NAME` out of `start open`, and the X test opened
Mousepad past enya. b3a71a299 puts it back and has the test open it as enya does; its build and runs are to come.

Played before the change (26 December, 06:07, Chrome, the copy with the first mend only): the word moves, by mouse from x 95 to 23 with the
numbers 87 pixels to the left, by finger 13 pixels to the left. Mousepad's window was not black in any picture, one each 0.2 to 0.3 s: by mouse,
two starts, "mousepad starts" stood until its text field was there; by finger the pictures ended before it had drawn. So the first
mend was enough for Mousepad started by enya; the second is for programs that draw long after their window opens, which nobody has played yet.
