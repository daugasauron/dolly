# A Dolly-native interactive Python environment for data exploration: a demo image and an amy package, small on purpose

- STATUS: CLOSED
- PRIORITY: 220
- TAGS: demo,python,packages,0.1.10

The owner, 5 December 2026: "create one 'jupyter like' image. It should not BE jupyter, it should be
a dolly native interactive python environment for data exploration. I want this as a demo image
and an amy package (so it can be installed in the desktop). Use a fable agent to think this through
properly and design a useful small scope. I don't want it to grow like jupyter did and becomes a
full IDE, I want it to be useful for research and exploration (pandas, matplotlib) etc." In the
scope of 0.1.10. Then: "the main thing you missed is being able to install other packages from pip
[...] One 'advantage' of dolly is that we never have to care about virtual environments etc or
security stuff, should make things easier."

Done when:
- the design's v1 stories pass in browser tests in Chrome and Firefox, on its own page and on the
  desktop, installed there with amy;
- a package pip installs from PyPI imports and runs in the same session, with no virtual
  environment;
- the design's non-goals are written down in its README, so that it stays small.

## State, 5 December 2026

The name is `cyndi` (the owner, after Cyndi Lauper). The design is `work/data-explorer/DESIGN.md`
(Fable, with pip). Its recommendations are accepted for v1:
- `cyndi-sales` has no `HTTP` rows, so PyPI and URLs work under the page's policy;
- SciPy is installed on demand by the pip line (a `scipy` package);
- `cyndi-sales` sits beside `python-data`.

An Opus subagent implements it on `feat/cyndi` (tree `work/nina`, round 6's images). Done, each
built as an image: the kernel ([`kernel.py`](../../demos/cyndi/kernel.py)), the app in Zig on
cimgui ([`cyndi.zig`](../../demos/cyndi/cyndi.zig), [`cyndi-io.c`](../../demos/cyndi/cyndi-io.c)),
the `cyndi` package and the `cyndi-sales` application, a tile in amy-gui's Programming row, the
README with the non-goals, and the `scipy` package that the pip line installs with amy
([task](../20261103-133557-scipy/TASK.md), closed).

The done-when holds on `feat/cyndi` (`e9ca9f9eb`), 5 December, headless Chrome and Firefox
(`build/cyndi/test-9.log` and `desktop-1.log` in `work/nina`):
- [`cyndi-browser.mjs`](../../demos/cyndi/test/cyndi-browser.mjs), v1 stories 1-5, its checks
  green squares the cells draw. In a session of system and cyndi, on a page that admits no PyPI:
  the kernel's check (with pip refused and its hint), a variable kept through an interrupt of a
  computing cell, a figure saved as a PNG the browser downloads and decodes, pip from a fixture
  index imported with no restart and recorded in the PEP 723 block, an upload a cell reads (Chrome
  87 s, Firefox 96 s). On cyndi-sales: run all draws the monthly revenue; humanize from PyPI and
  SciPy by the pip line (amy's package) import, compute and join the block; after a save and a
  reload, run all imports both again (Chrome 258 s, Firefox 284 s).
- Story 6: `desktop-category-apps-browser.mjs cyndi` installs cyndi from its tile, its window opens
  in IceWM (10-11 s), goes fullscreen and closes.
- The README lists the non-goals.

Not tested: a figure drawn on the desktop (the kernel is the page's), the page's clipboard in the
editor (`clipboard@0`, through `cyndi-io.c`), a click on a table's header (the kernel's sort is
tested, 2 million rows both ways). Typing is a key a frame: about ten characters a second in
headless Firefox, enough for a person. Found by the test, for a person typing as fast as Playwright:
a control chord (Ctrl+End) reaches the program by way of the runtime and may come after the keys
typed right behind it, so the test waits after a chord. (An Enter that came after the next keys
was cyndi's own event loop, below.)

Decided while building, against the design:
- Ctrl+. interrupts with `interrupt_main`, and a second press a second later sends SIGINT (the
  measurements below).
- Figures reach the app as RGBA files in /tmp, not through the pipe.
- A table's cells are formatted by pandas' own formatter (`format_array`, internal), else `str`.
- Exports (PNG, CSV) are written beside the file and offered with `download`; the upload asks for
  the name to save under, since upload@0 gives none.
- pip says only "no matching distribution" when the page's policy refuses its index: the kernel
  then asks the index itself, and the broker's PermissionError gives the hint.
- A quit button: on the page it is the way back to the shell.

The owner tried it (5 December, evening): "I like the concept but needs improvement". Done on
`feat/cyndi` the same evening:
- "syntax highlighting for python", now in scope (out of the README's non-goals). ImGui's field
  cannot colour; ImGuiColorTextEdit has no Python, is a second editor and is no longer kept. So
  the field keeps its editing and draws no text (its text colour is transparent), and
  `cyndi-io.c` draws its visible lines a token at a time where ImGui would: keywords in the
  accent, builtins and decorators in its darker shade (#c4ab4b), strings and numbers in the
  alert's (#e98773), comments quiet. Typing 120 characters showed in 0.34 s in Chrome (0.43 s
  before), 0.71 s in Firefox (`build/cyndi/measure/scroll.mjs`): ImGui no longer draws the text
  itself. Beside a transcript of tables and a figure: 0.34-0.66 s for 120 characters, 0.65-0.67 s
  for 122 Backspaces, in both browsers. Keys only lag while cells run and print.
- "the matplotlib plot doesn't render nicely": an 800-pixel figure was shown in the ~600 of the
  transcript, scaled, and ImGui's SDL renderer draws an image as two triangles, which SDL's
  software renderer samples nearest. The kernel now draws a figure wider than the transcript at
  the DPI that makes it as wide (`run`'s WIDTH), so it shows unscaled, as Agg drew it.
- "the scrolling on the right is really buggy and the text in the dataframes flicker": a table
  scrolled inside the transcript and took its wheel, and its ImGuiListClipper measured row 0 each
  frame before the visible rows, so the table asked the kernel for page 0 and the visible page in
  turn, without end, each answer replacing the other. A table now shows twelve rows a page with
  arrows to turn it, its columns as wide as its first page, and nothing in the transcript scrolls
  but the transcript. The test wheels over the transcript and checks six frames of it are one.
- "a searchable list of all pip packages (with version)": an installed button beside the pip line
  opens a list of every installed distribution and its version, with a filter (`list` request).

Two bugs the video agent found recording on 9080 that night, fixed on `feat/cyndi` (`7ab478a96`,
`526530a90`), measured in a session of 9080's cyndi-sales with the binary built in another tab
(`build/cyndi/dev/`, headless Chrome and Firefox):
- Typing corruption: the loop waited by taking the first event and pushing it back at the end of
  SDL's queue, so a key pressed and released in one batch arrived released, then pressed, stayed
  held and repeated (Enter put each letter on its own line; Ctrl could stick). The image's binary
  garbled one of three fast-typed lines; the fix typed five of five exactly (Chrome).
  `SDL_WaitEventTimeout(NULL, ...)` waits without taking it. amy-gui and the system monitor had
  the same loop, fixed too. The test types a line in one go and checks it exactly; `typeLines`
  goes.
- The installed list was stale: pip runs in a thread, so a list asked for during an install was
  answered with the one before it, and nothing asked again. Opened during `pip install calplot`
  it showed no calplot after "Successfully installed"; now the end of an install asks again and
  the open list shows calplot 0.1.7.5.

The owner's second round (5 December, night), done on `feat/cyndi` (`526530a90`):
- A rule (the comments' colour) above each `# %%` line and a faint band (the text's colour at 4%)
  behind the cursor's cell.
- Vim keys, off until the toolbar's vim button: normal, insert and ":" modes, the mode in the
  status line and a block cursor; the motions, counts, `d c y`, `x`, `p P`, `u` and Ctrl-R, `.`
  and `:w` README.md lists. A key normal mode takes is acted on in the field's next callback, and
  no event is taken before then, so the keys after it go where its mode sends them. Meanwhile
  `SDL_PumpEvents` moves them into SDL's queue: left in the page's input ring (256 records), a
  burst typed after `o` overflowed it and the rest was dropped, Escape and `:w` among them
  (Chrome lost everything after 129 characters, both times). The same ring bounds the test: a
  cell of 200 characters typed in one go overflowed it in Chrome before cyndi's next frame (a
  Ctrl+L lost with it, so the check passed on the last cell's square). The test types in bursts
  of twenty keys, cyndi idle between them, which is also where the old loop reordered keys;
  `typeLines` had hidden this.

On round 7's images (`feat/cyndi` with round 7's images commit merged, cyndi, cyndi-sales,
amy-gui, the system monitor and the desktop rebuilt), 6 December: `cyndi-browser.mjs` passes,
the session in 208 s (Chrome) and 213 s (Firefox), cyndi-sales in 229 s and 210 s
(`build/cyndi/test-r7.log` in `work/nina`); `desktop-category-apps-browser.mjs cyndi` opens it
from its tile in 9.7 s in both (`desktop-r7.log`). ImGui's undo
  takes typed characters one at a time, so `u` undoes vim's own changes, a list of what each one
  replaced. Escape no longer reaches the field, vim on or off: ImGui's field undid every edit
  since it was clicked.
- "the page in firefox is slightly too large": the document never overflowed (Chrome, Firefox,
  headless and windowed); cyndi's own ImGui window did, by 7 pixels, its footer budget a few
  pixels short, so the wheel moved the whole window. The footer now holds the status line exactly
  and the window takes no wheel. The test checks the document fits and the toolbar stays still
  under the wheel.
- Files to the host: a download button lists the files in HOME and beside the file (the kernel's
  `files` request), with a filter, and hands the chosen one to `download`, beside each table's
  save csv and figure's save png. The empty transcript and the README say how files come in
  (upload) and go out.

The owner's third round (6 December, for 0.1.10, "quality over speed"), on `feat/cyndi-agent`:
- Vim's visual mode (`1f0b348d3`): `v` and `V`, motions extending the selection the field draws,
  `d x y c > < p` on it, `o`, Escape; `>>` and `<<` in normal mode.
- "upload to not ask for a filename": upload@0 itself changed (`c29145730`, `385578cf5`), the
  coordinator's decision: the page sends the picked file's name as the transfer's first chunk,
  and a destination that is a directory takes it, one path component only. cyndi's upload opens
  the picker at once and lands the file beside the file (`ed06190c8`). It moves the ABI digest,
  in the seed: a round restamps.
- "add an agent into it": the console under the transcript (`76801bd44`), a shell on a
  pseudo-terminal whose screen is libghostty-vt drawn with ImGui; the cyndi command (cells, read,
  write, add, run, output) over a local socket; Pi's cyndi skill. In a session on 9082, Chrome:
  Pi's TUI in the console against a scripted model ran `n=$(printf ... | cyndi add) && cyndi run
  "$n"`; the transcript showed the cell's figure and Pi got back "[1] From Pi: done / a figure,
  100 by 100" (`build/cyndi/dev/pi-*.png`).
- Found rehearsing the console's test: cyndi routed a key as it polled it, while ImGui acts on a
  click frames later, so keys right after a click went where keys went before it (`:w` after
  turning vim on was typed into the editor; the console lost its first keys), and Ctrl+Enter
  right after typing ran the text without its last keys. Now a click or a shortcut waits for
  ImGui to take what it holds, and nothing is taken while it holds a click (`7fabcc80d`). The
  test sends a click and the keys after it in one burst: it passes with the fix and fails
  without it (`745750989`).

## Measurements, 5 December 2026

In a python-data session, headless Chrome and Firefox (`build/cyndi/measure` in `work/nina`).

| What | Chrome | Firefox |
| --- | --- | --- |
| `python -c pass` | 0.14-0.34 s | 0.10-0.22 s |
| `import numpy` / `pandas` / `matplotlib.pyplot` / `seaborn` | 1.0 / 3.5-4.2 / 2.5-3.0 / 0.6 s | 0.8 / 3.0 / 2.3-2.4 / 0.5 s |
| A 800x500 figure: `draw()`, `buffer_rgba()` copied, a PNG | 0.18 s, 1 ms, 0.18 s | 0.18 s, 1 ms, 0.17 s |
| Its 1.6 MB of RGBA to a child: through a pipe, through a file in /tmp | 0.15 s, 5 ms | 0.16 s, 8 ms |
| `pip install tqdm` from PyPI (an 80 kB wheel), then its import | 4.2 s, 0.6 s | 4.6 s, 0.8 s |
| `pip install --no-cache-dir humanize` | 3.0 s | 4.0 s |

pip reaches PyPI from both browsers with no preflight failure: the broker drops pip's transport
headers (`page/http-policy.mjs`) and PyPI's GETs are CORS-enabled. Figures go from the kernel to
the app as a file of RGBA, not through the pipe.

Interrupts, KeyboardInterrupt's delay after the interrupt was sent:

| The cell | `_thread.interrupt_main()` from a thread | SIGINT from another process |
| --- | --- | --- |
| `while True: pass` | 12-15 ms | the process ends, status 130 |
| the same, with a second thread blocked in `os.read` | - | the process ends, status 130 |
| `np.sort` of 20 M values (2.4 s a call) | 0.73-0.77 s: at the call's end | the process ends (once in Firefox the call returned at 0.498 s and it lived) |
| `time.sleep(6)` | 5.0 s: at the sleep's end | 0-5 ms |

So the design's question is answered: SIGINT trips the 500 ms rule on a computing CPython. Signals
go to the main thread alone (`host/threads/kernel.c`), and it makes no system call while it
computes. cyndi interrupts with `interrupt_main`: Python code at once, a native call as it returns,
HTTP waits too (`_dolly_transport` polls every 10 ms). A cell that still runs then waits in a
system call or computes in native code; a second interrupt, a second or more later, sends SIGINT,
which takes a waiting cell back and ends a computing kernel, as a restart would.

The kernel's check in each browser: from its start to its first message 0.7-1.6 s, the first pandas
cell 2.3-5.2 s, the first pyplot cell 1.7-4.0 s, a frame of 2 million rows shown and sorted both
ways 1.0-2.8 s, an interrupt 6-8 ms, a pip install of a local wheel (amy asked first) 3.0-5.8 s.

## Closed, 9 December 2026

cyndi is in v0.1.10 (`e9ca9f9eb` and later), on the site and in amy. Round 10o (`b08125a3f`) passed
`cyndi-browser.mjs` (a session, cyndi-sales, the console with Pi) and the desktop's category apps
test, which opens cyndi from its tile.
