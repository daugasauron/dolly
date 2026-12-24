# cher used by somebody new: find, fetch and open programs in it, tiles, one leader

- STATUS: OPEN
- PRIORITY: 210
- TAGS: cher,enya,amy,owner

The owner, 25 December 2026 (20261225-074124-next-version): "Improve cher, amy in cher etc."; the anchor
is Neovim: tiles, one leader, hints, flat, quick first.

## State (25 December 2026, branch next/cher)
Written, compiled and tested natively; no image built of it yet, no browser has run it. What is left: the
images `enya`, `cher-apps`, `cher-build`, `cher-session`, `cher`, `landing-home`; plays on a PC and an emulated
phone; `enya-browser.mjs` for what is new; the first tap and the second finger.

## What somebody new meets
The image `cher` as released, Chrome on the card, 1600x900 and an emulated phone of 390x844, 25 December, 07:48
to 08:06, pictures looked at one by one.

| | what happens | now on the branch |
| --- | --- | --- |
| First screen | a dark page with a prompt and, small, `1 2 3`. Nothing says that there is a key, a menu or a program | enya is open over the terminal with what there is; the bar begins with `` ` menu``, which a click opens too |
| Finding the keys | only by the README. The panel, once open, covers the top left of the terminal, where the prompt is | in the bar; the panel is a band at the bottom |
| Starting a program | the launcher knows five: "calc" and Enter close it without a word, though amy has a calculator | everything amy has is found, by name or by what it is, with its size; Enter fetches and opens it |
| Packages | a second window of another kind: typing a name there presses its one-letter keys (a, c, u) and changes the list; 316 rows, libraries among them; no size | one place for both, typing only searches, programs before libraries |
| After an install | from the terminal it ends in 12 lines about files and no word on how to start it. The launcher lists Galculator then; Enter on it does nothing and says nothing (it has no display to open on) | it opens, an X program in an X server's window |
| An install that fails | "publishes no such package", in a terminal alone | in the row, in words, and Enter tries again; a program that ends at once shows what it said in a terminal |
| A second window | opens over the whole of the first: nothing shows that there are two | they share the screen; the one before keeps the left half |
| Between windows | `` ` c Tab``: three keys, the group stays open over the window until the leader again | `` ` h j k l`` or the arrows, or a click |
| Closing | `` ` c q``; a window alone has no bar and no cross | `` ` q``, and a cross in the bar where the window has none |
| Which window am I in | nowhere where it is alone | its title is in the bar |
| Workspaces 2 and 3 | Ladybird, which cannot load its page here ("Unable to connect"), and a library's example | a terminal and enya, no more; Ladybird is fetched by one Enter (66 MB). It was 194 of the image's 272 MB unpacked, and the first frame waits for all of it: 3.1 to 4.8 s, three starts at load 50 to 58 (measured by agent R2) |
| Phone: the bar | 24 device pixels, 8 of the phone's: unreadable | at the screen's scale, 32 of its pixels |
| Phone: the keys | tiles for halves and the centre, useless there; "fullscreen or window" runs into the next tile | only what a finger needs: find, terminal, files, close, whole screen, next, move, workspaces |
| Copying | a drag marks, and the page takes it; nothing says so | the bar says `clipboard: 12 letters` for three seconds |

Not a fault of cher's: a program with no icon of its own has none in the list; amy knows no sizes, so enya
shows them only for programs in cher's list (`needs/03-packages-dont-say-their-weight.md`).

## Decisions
- **Few keys at each step.** The owner, 17 December: "All shortcuts should be from the leader, then drill down", little in
  the panel at each step. So the first step holds what is used all the time (find, terminal, files, close, whole screen,
  next window, the window left, below, above, right) and two groups: size and place, workspaces.
- **What the image starts** changes what the owner said then ("workspace 1 is terminal, workspace 2 is a demo of some imgui
  app"): the example and Ladybird no longer start by themselves. They made the start wait and filled two workspaces that
  somebody new did not ask for. If he wants them back it is two lines in `Dollyfile-cher-session`.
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
- `demos/enya/test/face.mojo` (native): what amy's lines mean, what queries find, pictures of the window.

## Done when
A person who has never seen cher starts a program that is not there, with the keyboard alone and with one
finger, without reading anything outside the screen; the browser tests pass in both browsers; the owner has
seen it.
