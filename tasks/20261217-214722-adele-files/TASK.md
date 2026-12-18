# adele: cher's file browser and picker, its core in tina

- STATUS: CLOSED
- PRIORITY: 900
- TAGS: cher,tina,files,owner

## The owner, 17 December 2026, about 21:45

"Cher will also need it's own file picker/browser. Partly to be used to browse files, but also to
interact with programs etc. I want the core in tina and then some package (you name it after the
naming convention). I'm going to bed now, work until 7am. I will check the progress."

## Decided (the name the owner left to me)

The owner, about 21:49: "Liza isn't good enough" (my first name). `adele` (the owner's shortlist of
singers known by a first name), the owner: "adele is superb". The package, a window on
whitney that browses files and picks them. Its core in tina: the directory model (listing, sorting,
filtering, metadata) and the picking protocol a program uses (run `adele pick`, read the chosen paths
from its standard output, as zenity's file selection; nothing in the kernel). Every command a key
(tasks/20261217-211120-cher-keys-bar's rule): Neovim's keys to move, Enter to open or pick, a leader.
Its first user: Ladybird's file picker on whitney (on_request_file_picker, now "none chosen").

## Next

After the cher keys/bar list (tasks/20261217-211120-cher-keys-bar).

## Built and tested (17 December, 22:25 to 23:55)

- tina/directory.mojo: a folder's entries (folders first, then by name), narrowed by a query, hidden
  ones on request; `pick(start, multiple, folders)` runs `adele pick` and reads what it printed.
- adele (demos/adele, PACKAGE adele): a whitney window; j/k, g/G, PageUp/PageDown, l/Enter open, h up,
  / find, . hidden, space marks, y copies the path to /dev/clip, q/Escape; `adele pick [--multiple]
  [--folders] [DIR]` prints the paths picked, one a line, status 1 where cancelled; anything else is
  opened by ~/.config/adele/open. In cher's session under leader o (in /workspace).
- demos/adele/test/adele-browser.mjs: picks by keys, by marks and by a find, and a cancel: passed in
  Chrome and Firefox (work/evidence-2026-12-16/cher-tests.log).
- Ladybird's file inputs (demos/ladybird/ui/BrowserWindow.cpp, pick_files): `adele pick [--multiple]`
  run by popen, its output read by a notifier while the window draws on, each path's bytes handed to
  the page. Built into cher's image; its test (ladybird-whitney-browser.mjs: a click on a file input,
  Enter in adele, the page's title the file's name and text) is written on merge/cher-round and runs
  with the merge's images after round 16e.

## In main (18 December, 06:22)

Merged into main --no-ff (33199c69f) on the core round (aretha@0): merge/cher-round, its images built
on the round's (seed to lint on a5b72fddc, work/night-2026-12-09/round-cher.log). Fixed on the way:
imgui-x11 compiled against the backends' headers the imgui package no longer installs (a5b72fddc);
adele's and Ladybird's tests named aretha@0, which cher-build requires since the round (2dd5b6c56).
Passed in Chrome and Firefox (work/night-2026-12-09/cher-tests.log, night-1201/build/cher-tests-*.log):
tina.test.mjs; cher's workspaces, cher, sdl-cher, nest, spaces, phone-shell and surface; adele;
Ladybird on whitney on the GPU and the CPU, its file input picked through adele ("picked hello.txt
hello from adele"); ImGui and C windows on whitney; ImGui on SDL2; deep-hedger. Served on 9157 from
night-1201 (unit cher-serve, /cher/ and /cher-cpu/; it replaced laneb-tryit-serve's pre-merge tree):
both boot to the bar and the terminal's prompt in Chrome.

## Closed (18 December 2026, 09:12)

adele is in main (33199c69f), cher's file browser under leader o and Ladybird's file picker (the upload through adele passed in both browsers, on the GPU and the CPU). The owner's next asks for it (a bar of buttons, a dotfile for the bar and the tooltip, the shorter tooltip) are tasks/20261218-073206-cher-morning-feedback's item 3, done there.
