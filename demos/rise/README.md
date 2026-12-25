# rise

A city that is built of its own code, and any other program as a city while its compilers work.

**This city.** Each house is a function that draws it: `height` says how high the houses are, `cars` puts the traffic in the
streets, `sound` is what one hears. C functions are houses of stone, the shaders of the graphics card houses of glass. Go into
one and pull a yellow number: the city follows the hand, since the number is compiled into it as one that can move. Let go, or
type, and the file is compiled by the tab's own Clang (`cc -shared`, then `dlopen`) or by the card, and taken into the city
while it runs. Code that does not compile sets its house on fire, and what ran before runs on. A new function grows a house of its own. A function that brings the city
down is taken out, and the city stands up again as it was. `void NAME(void)` in any C file draws, once a picture; `yours` is
an empty lot. The files are in `~/city`: `vi` and `git` see them too.

**A program.** Each source file has its lot, in streets by folder; its house goes up as long as the compilers are busy with it,
and a header is as high as all that is spent on reading it. It is night while the build runs, day once the program stands. The
strip at the foot is time: one row for each compiler. Touch a file, break it or open it in `vi`: only what depends on it goes up
again. Git was built when the image was, and its city shows at once how that went; what is changed is compiled here. Type a name
to find a file; Ctrl+V makes a project of the C or C++ on the clipboard.

- `rise-seen`: the command `seen`, which writes down what a build does.
- `rise-git`: Git, built under `seen`, with the record of its build.
- `rise-projects`: Lua's sources and a small program in C++ (`yours/`).
- `rise-build`: the command `rise` and the city's own code (`city/`), built.
- `rise`: all of it in cher, with a terminal.

`seen COMMAND...` runs a build. It puts itself on `PATH` under the compilers' names, so make starts it for each compile; it
starts the real one with `-H`, and writes who reads what, and when, as lines to `$SEEN`. `rise LIST` reads them as they come.
A compiler started from the terminal writes there too. What is shown is in `/tmp/rise/state`, for scripts and assistants.
Any folder in `$HOME` with a `Makefile` is a project; a line in the list (name, folder, what make is told, what to run, with tabs
between) says more about one.

`town.h` is the town and the record; `card.h` asks the graphics card, in a process of its own (`rise -card`), since a process
has one lease on it and whitney takes that for the window; `self.h` finds the city's functions, compiles them and takes them in;
`code.h` is the code one changes; `city/` draws. Test: [`test/rise-browser.mjs`](test/rise-browser.mjs).
