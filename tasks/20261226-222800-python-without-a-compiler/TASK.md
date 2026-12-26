# Python alone brings a C compiler along

- STATUS: OPEN
- PRIORITY: 60
- TAGS: next,packages,python

The owner, 26 December: "Nothing should pull in those extra stuff unless it needs it." Python opened alone from the landing page takes 62.3 MB, 72.6 MB inside
cher (one play each, Chrome, empty browser). The small image itself is 7 MB unpacked, Python's package 52 MB, and the package installs `cc`, 122 MB unpacked,
because pip compiles every package that has no wheel for Dolly.

To decide: whether pip can fetch the compiler when it first has to compile, with a line that says so, instead of every Python carrying it. Python is under some
180 images, so this goes into a full round, with what else is found: which other packages bring a compiler or a toolkit that their program doesn't use.

Done when Python opens to its prompt without the compiler, and `pip install` of a package with C in it still works.

Compressed, by the catalog's records (agent 01, 26 December): the compiler is 30.5 MB of Python's 46.9, Mojo's 52.8, Rust's 93.9, Zig's 117.6 and OCaml's 64.0 MB.
Go (75.5), Neovim (8.9) and tmux (0.6) bring none. Lean, Emacs and the windowed programs aren't weighed yet.
