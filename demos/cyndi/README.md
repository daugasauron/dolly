# cyndi

A workbench for exploring data in Python, small on purpose: one plain `.py` file, split into cells
by its `# %%` lines, beside a transcript that only grows. pandas, Matplotlib, NumPy and seaborn are
there; `pip install` brings the rest into the one site-packages, with no virtual environment.
`python3 FILE` runs the same file as a script.

```mermaid
flowchart LR
  A["cyndi<br/>Zig, cimgui, sdl2-x11"] -- "run, rows, interrupt, pip<br/>(frames on a pipe)" --> K["kernel.py<br/>one namespace"]
  K -- "output, values, tables,<br/>figures (RGBA files)" --> A
  K -- "amy install, pip install" --> P["the one<br/>site-packages"]
```

## Use

- `cyndi-sales` opens it on `~/explore.py`: four cells over `~/data/sales.csv`, with the results of
  the run its image was built with, marked so, until a cell runs. On the desktop,
  `amy install cyndi` (Programming, in amy-gui) opens it in an X window. `cyndi [FILE]` opens a file,
  else `explore.py` in `HOME`.
- Ctrl+Enter runs the cell under the cursor, Shift+Enter runs it and goes to the next,
  Ctrl+Shift+Enter runs them all and stops at an error. Ctrl+L clears the transcript, Ctrl+S saves;
  the file saves itself a second after an edit and before each run.
- One leader key as cher's: `` ` ``, then a letter. Its panel, which the button at the bar's right end
  opens too, lists every command: the cells (`j`, `k` go to the next and the one before), code,
  results or both, packages, files, the console, restart, vim, larger and smaller text, quit. The
  leader twice types itself; in the console it is a key like any other.
- The file's PEP 723 block shows as one line, "needs pandas, matplotlib", until a press on it or the
  cursor opens it; the file is not changed.
- Beside each cell's title a sign says what its last run came to: ran, ran but the text has changed
  since, failed, waiting; a press on it runs the cell. The line between the panes moves. In a window
  under 720 pixels one pane shows at a time, and a finger scrolls what it moves over.
- A cell's last expression is shown, unless the cell ends with `;`, and so is `show(value)`, which
  exists only in cyndi. A DataFrame or Series is a table of twelve rows a page, which its arrows
  turn and its headers sort, whatever its size: the kernel sends each page. A figure is its pixels,
  drawn no wider than the transcript: each pyplot figure shows when its cell ends, or at
  `plt.show()`. Matplotlib starts with the window's colours and font (`plt.style.use("default")` gives
  its own), and a legend it may place where it likes (`loc="best"`) stands beside the plot. Text has a copy button under the pointer; tables save as CSV and figures as PNG, offered as
  downloads.
- Once the window stands, Python loads the installed packages the file imports, so the first run
  need not; the status line names them. A cell run meanwhile waits for the one that loads.
- Ctrl+. interrupts the running cell and those that wait behind it, also while Python starts
  (while a package loads, once it is in):
  Python code at once, a native call (a NumPy sort) when it returns. A cell
  waiting in a system call (`time.sleep`, a child process) needs a second Ctrl+., a second or more
  later, which sends SIGINT; that also ends a kernel computing in native code, as a restart would
  (Dolly ends a process that does not take a signal within 500 ms). A package whose import a cell
  began and Ctrl+. broke off may need a restart.
- The packages panel takes `pip install`'s arguments. A name in amy's index that is one of its Python
  packages installs with `amy install` first (SciPy, built in Dolly), then pip; the new module
  imports with no restart, and the requirement joins the file's PEP 723 block. A cell run during
  an install waits for it to end. A file opened with
  requirements not installed shows them, with an Install button. The panel lists every installed
  distribution and its version, with a filter.
- Installed packages, files and data survive a reload once the session is saved (Ctrl+Shift+S, the
  page's); the kernel's variables do not: run all rebuilds them.
- Files come in with the files panel's upload: it opens the browser's picker and saves the file you choose beside
  the file, under its own name (never over a file of that name). They go out with the same
  panel, which lists the files in `HOME` and beside the file, with a filter, and offers the one you pick
  to the browser as a download; each table's CSV and each figure's PNG button do the same
  for theirs. `pd.read_csv(URL)` fetches through
  the page's HTTP policy. `cyndi-sales` has no `HTTP` rows, so PyPI and any HTTPS
  URL are reachable there, and so an installed package can send what it reads anywhere.
- The console button opens a shell under the transcript, on a pseudo-terminal; its screen is
  Ghostty's terminal library, as Dolly's own terminal's. A click gives it the keys, the wheel
  scrolls its history, a drag selects (a double click a word) and copies when it ends,
  Ctrl+Shift+V or Cmd+V pastes. In it, the `cyndi` command works on the notebook in
  the window, for you or for an agent there (Pi with Dolly's tools, `amy install pi-dolly`,
  finds the `cyndi` skill cyndi installs):
  - `cyndi cells`: the file, the kernel, each cell's number and title;
  - `cyndi read N`, `cyndi write N`, `cyndi add`: a cell's text; a cell replaced, or added at
    the end, with the text on standard input;
  - `cyndi run N`, `cyndi run all`: runs, waits and prints each run as text: what it printed,
    its value or error, a table's first rows, that it drew a figure;
  - `cyndi output [RUN]`: a run's again, else the last run's or pip's.

## Vim keys

The leader's `v` turns them on (they start off); the status line shows the mode. They are a few
of vim's, not vim:

- normal mode: `h j k l`, `w b e`, `0 $`, `gg G` (a count makes them a line number), with
  counts; `x`, `dd`, `yy` and `p P`, with counts; `d`, `c` and `y` before a motion
  (`dw`, `cw`, `d$`, `y2j`); `u` and Ctrl-R, which undo and redo what vim's keys changed;
  `.`, which repeats the last change; `i a I A o O` to insert, Escape to leave; `>>` and `<<`
  (and `>` or `<` before a motion) indent lines by four spaces and back;
- visual mode: `v` selects characters and `V` lines, which the motions extend; `d x y c > <` act
  on the selection and `p` puts the register in its place; `o` goes to its other end, Escape
  leaves;
- `:w` saves;
- the arrows, the mouse and cyndi's chords (Ctrl+Enter and the others) work in every mode.

## Not in it

It stays small: these are left out on purpose.

- a debugger, a language server, completion;
- extensions, other languages, collaboration;
- `.ipynb`, stored outputs, rendered markdown, widgets;
- interactive figures (pan, zoom), a variable inspector;
- virtual environments, a package browser, an uninstall UI;
- several files or kernels, `input()`;
- more of vim: visual block mode, registers, searches, macros, other `:` commands.

## Images

- `cyndi`: the workbench, with pandas, Matplotlib, seaborn, Ninja, upload and download.
- `cyndi-sales`: cyndi on the page with a sales file open; its quit button leaves a shell.

## Key files

- [`cyndi.zig`](cyndi.zig): the window, cells, transcript, tables, panels, the leader;
  [`cyndi-io.c`](cyndi-io.c): ImGui's settings, the editor's callback and vim keys, and on the
  page the clipboard (`clipboard@0`) and the interrupt key as a key;
  [`cyndi-console.c`](cyndi-console.c): the console; [`pi-skill.md`](pi-skill.md): what Pi reads
  of the `cyndi` command.
- [`kernel.py`](kernel.py): the kernel and its protocol, described at its head;
  [`record.py`](record.py) keeps a file's run for cyndi to open with.
- Tests: [`test/kernel-check.py`](test/kernel-check.py) drives the kernel over its pipes;
  [`test/cyndi-browser.mjs`](test/cyndi-browser.mjs) runs it and the app,
  [`test/cyndi-console-browser.mjs`](test/cyndi-console-browser.mjs) the console in
  `cyndi-sales`, with Pi installed there as a user installs it.
- Measurements and decisions: [task](../../tasks/20261205-033039-data-explorer/TASK.md).
