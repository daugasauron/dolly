# rise

A known program as a city, while the tab's own Clang builds it: Git, Lua, QuickJS, Ninja, zstd and jq.

Each source file has its lot, in streets by folder; its house goes up as long as a compiler is busy with it, and a header is as
high as all the time spent on reading it. The compiler's own headers stand on an island beside. It is night while the build runs,
day once the program stands. The strip at the foot is time: one row for each compiler.

A project's city goes up at once, from the record of its build when the image was made. **Rebuild** brings all of it down, at any
moment, and builds it again here. A click on a house opens its file; saved (Ctrl+S, or by closing it), it is compiled with all that
depends on it, and only those houses go up again. An error is a fire in the house it is in, and a red line in the file.
**Try it**, once a program stands, runs what was compiled: a shell in the project's folder, with its first command typed.

- `rise-seen`: the command `seen`, which writes down what a build does.
- `rise-git`: Git, built under `seen`, with the record of its build.
- `rise-projects`: the other five, the same way, and the list of all.
- `rise-build`: the command `rise`.
- `rise`: all of it, `rise` over the whole page.

`seen COMMAND...` runs a build. It puts itself on `PATH` under the compilers' names, so make starts it for each compile; it
starts the real one with `-H`, and writes who reads what, and when, as lines to `$SEEN`. `rise LIST` reads them as they come. A
project is a folder with a makefile, `/usr/share/rise/NAME.seen` and a line in the list, with the command that tries it: its makefile says which headers an object
was made from (`-MMD`), its products are `*.o`, `*.a` and the programs, and `make` has nothing to do in it as it is shipped. What
is shown is in `/tmp/rise/state`, for scripts and assistants.

`town.h` is the town and the record; `sights.h` what moves in it; `card.h` asks the graphics card (`city.wgsl`), in a process of its
own (`rise -card`), since a process has one lease on it and whitney takes that for the window; `panel.h` is the panel beside the city, `code.h` the editor and
`terminal.h` the terminal (libghostty-vt) in it;
`projects/` holds the makefiles. Test: [`test/rise-browser.mjs`](test/rise-browser.mjs).
