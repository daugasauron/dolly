# cc knows only the options someone met before, and cannot give LLVM's text

- STATUS: CLOSED
- PRIORITY: 180
- TAGS: compiler,ports,unlock

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** Two demos read a program as the compiler sees it: `strata FILE.c FUNCTION` shows a
function after each step of the optimizer, `every-moment FILE.c` marks each write into an array. Both ask the compiler for its own text
(`cc -S -emit-llvm`), with the variables' names in it. Dolly's `cc` refused all 14 C programs tried (24 December, in Chrome):

    cc: unsupported option: -fno-discard-value-names        (status 64)

**Measured.** 14 of 14 refused, `scratch-07/em-real.mjs plain`. Native clang 24 takes the same line for all 14.

**Where.** `programs/compiler.cpp`, `parse`: about 70 options by name, lines 356 to 660; everything else that begins with `-` ends at
line 664. Not known: `-emit-llvm`, `-mllvm`, `-fno-discard-value-names`, `-save-temps`. The driver always gives cc1
`-discard-value-names`, and `-S` sets the output's kind itself, so `-S -Xclang -emit-llvm` ends with "action specified previously".

**Why the list is closed.** So that no build has an option silently ignored: `tasks/20261123-232006-tail-call/TASK.md`, line 57. That is
a reason against ignoring options, not against passing them on. What cc doesn't know Clang's own table knows, and would refuse or do.

**What else fell out of it** (from the tasks and recipes, not measured anew):

| Option | Who passes it | What was done |
|---|---|---|
| `-mtail-call` | Janis, Ladybird's interpreter | `-Xclang -target-feature -Xclang +tail-call` |
| `-fno-check-new` | Poppler | taken out in its recipe |
| `-iquote` | tmux | `-I` |
| `-fcommon` | the GTK programs | `--allow-multiple-definition` |
| precompiled headers, `-fpch-instantiate-templates` | LLVM, Qt | switched off |
| `-s`, `-ftemplate-depth=` | Godot | taught to cc on 7 November |
| `--profiling-funcs` | rustc | taken out |
| `-gdwarf-4` | libc++, Emscripten's libraries | through `-Xclang` |
| `-fno-discard-value-names`, `-emit-llvm` | strata, every-moment | below |

Each was found by a build that stopped, and most were gone round one by one.

**The way round, without touching cc.** `cc -flto -g -Xclang -disable-llvm-passes -c FILE -o x.bc`, then `llvm-dis` and `opt` of the `llvm`
package, and the names put back from the debug information (`demos/strata/named.mojo`, 90 lines). It costs an install of 341 MB where the
compiler that is there already holds the same code.

**What it would unlock.** Any tool that looks at or changes a program between C and wasm, with the compiler alone; upstream builds whose
flags nobody has met yet.

**Ways.**
1. `-emit-llvm` with `-S` and `-c`, `-mllvm VALUE`, and `-f[no-]discard-value-names`, in the driver. About 15 lines (a guess).
2. An option cc doesn't know by name goes through Clang's own option table (`clang::driver::getDriverOptTable`): what is one of cc1's
   options too is passed on, the rest is refused as today, by name. Nothing is ignored, and the list above needs no more rows.

Both change the seed: `cc` is in every image, so it goes with a round that is run anyway.

**How to know it's done.** `cc -O0 -S -emit-llvm -fno-discard-value-names f.c -o f.ll` writes the text with `%sum` in it, `cc f.ll` is
another question. For way 2 also: tmux with `-iquote`, Poppler with `-fno-check-new`, unpatched; and `cc -fno-such-thing` still fails.

Closed 25 December 2026, not done: into 20261224-021853-driver-is-a-hand-list, which refers to the table here.
