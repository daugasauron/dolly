# languages

Nothing here has run in a browser. "Before" is measured (last full round); every "expected" is an
estimate from that round's per-browser times, less the steps cut. Checked so far: `node --check` on
each changed test, `demos/packages.test.mjs`, the lint, the demos' unit tests, and the new Meson
sdist, which builds and imports under native CPython 3.14 (not yet in Dolly).

One browser: `browser: process.env.DOLLY_BROWSER`, Chrome by default. The six compilers (go, lean,
llvm, ocaml, rust, zig) default to Firefox: the round builds images with compilers in Chrome, so
Firefox is the half a build does not run. It costs about 75 s of test time over Chrome.

## Browser tests

| file | s before | claim it alone proves | verdict | what changed | s expected |
| --- | --- | --- | --- | --- | --- |
| libc-test/libc-test | 478 | musl's 690 programs give the statuses of expected.txt | FASTER | Chrome alone (both gave identical lists on 1 and 3 December); plain and pthread side by side; the 7 programs expected to time out (7 x 20 s, 140 of the 232 s) beside them. Same programs, same 20 s limit, same list, compared sorted | 55 |
| ocaml/fixpoint | 433 | the compiler reproduces itself | REMOVE | Dollyfile-ocaml runs the same `make bootstrap` when the image is built, and fails without the fixpoint | 0 |
| ocaml/ocaml | 18 | amy installs it; the toplevel at the terminal; unix, str, a domain, a thread, processor time | FASTER | Firefox alone | 9 |
| python/python | 265 | CPython's processes, terminal, ctypes, HTTP; pip installs and builds; embedding | FASTER | Chrome; two boots are one `default` session; pip builds a Meson project of one C extension, not NumPy (its recipe builds NumPy with pip). The regression kept: Meson needs the session's ninja. The DOLLY_PYTHON_PACKAGES flag and its Pandas build are gone | 50 |
| python/python-data | 168 | the data libraries, each extension module loads, a plot in the terminal; scipy, openblas, pylsp installed alone | FASTER | Chrome; five boots are three; numpy is checked in scipy's session, which brings it | 65 |
| lean/lean | 227 | lean and lake in a session on stack@0 | FASTER | Firefox alone; theorems and program are one file, one lean start less | 115 |
| rust/rust | 217 | threads, proc macros, Cargo's registry and Git, cargo test, Tokio over http@0 | FASTER | Firefox alone; the proc macro by hand with rustc (Cargo builds the same one), the repeated build and the local-only build are gone | 100 |
| rust/vendor-crates | 38 | vendor-crates resolves, locks, refuses a bad checksum | FASTER | Chrome | 16 |
| rust/amy | 30 | rust, cargo, rg, fd, protox, cbindgen each installed alone | KEEP | see amyCases below | 30 |
| go/go | 165 | go build, run, get; goroutines on a blocked read; signals; exec; http.Get | FASTER | Firefox alone; seven links are two; SIGTERM waits for the program's ready line, not 1 s | 50 |
| zig/zig-llvm | 148 | build-exe, translate-c, zig build, the shipped maker | FASTER | Firefox alone; four builds are two | 60 |
| llvm/llvm | 127 | the llvm package's tools and libraries | FASTER | the llvm-cc half (78 s) removed: that compiler is every image's cc, and test/cpp-browser.mjs has the same 640-call chain, C++ and exceptions in both browsers; the package half in Firefox | 29 |
| javascript/javascript | 108 | qjs, Janis against Node, HTTP aborts, UTF-8, Rollup, late reads | FASTER | Chrome. Over 30 s: some sixty commands in one boot | 43 |
| javascript/janis-install | 15 | the installer against a registry | FASTER | Chrome | 6 |
| javascript/amy | 25 | quickjs, janis, typescript installed alone | FASTER | six sessions are three; janis-install's own is janis-install-browser.mjs | 19 |
| cmake/cmake | 61 | CMake projects, Threads, libuv's suite and TTY | FASTER | Chrome | 30 |
| cmake/amy | 26 | cmake, SDL2 found by CMake, libuv installed alone | KEEP | | 26 |
| emacs/emacs | 22 | editing, M-!, C-g, leaving | FASTER | Chrome; installs with amy, so it is the package's test too | 10 |
| emacs/amy | 10 | emacs installs alone | MERGE | into emacs-browser.mjs | 0 |
| neovim/neovim | 12 | paste, mode line, resize, terminal restored | FASTER | Chrome; the resize is waited for on the screen (was 500 ms); reads the manual page | 6 |
| neovim/amy | 14 | lua, utf8proc, tree-sitter installed alone | MERGE | nvim's session went into neovim-browser.mjs | 11 |
| tmux/tmux | 15 | a pane's shell, the server in ps | FASTER | Chrome; three boots are one | 3 |
| tmux/amy | 13 | libevent, libterminfo installed alone | KEEP | | 13 |
| zsh/zsh | 9 | functions in pipelines, completion | FASTER | Chrome | 3 |
| total | 2644 | | | | about 750 |

## Unit tests, artifacts, lint

`test:source` 24 s, `test:artifacts` 32 s and the lint 0.4 s (measured here) run once a round: not
where the time goes. The longest are the core's: snapshots sealed to their recipes 26 s, Slop under
sanitizers 22 s. Both are worth it. In demos every test but the ones named takes under 1.7 s.

| file | claim | verdict |
| --- | --- | --- |
| rust/recipes.test | headless images without Rust carry no SDK | REMOVE: skips every image with a display, which is every application |
| zero-ad/recipes.test | the recipe has two rows and lacks one | REMOVE: restates the recipe |
| studio/studio.test | the archive holds what lint and build import | KEEP; its test of the help notification removed (a nicety) |
| studio/literal-filenames.test, javascript/literal-filenames.test | `$&` in names stays literal | KEEP |
| javascript/utf8, response, file-url, janis-hash, janis-compatibility .test | Janis answers as Node does | KEEP |
| packages.test, gpu-window-list.test | each demo package is used; GPU tests are listed | KEEP |
| tina.test | the C and Mojo records agree | KEEP |
| pi/pi-tools, pi/recipes, pi/desktop-tools .test | Pi's shell and edit tools; packages it suggests are published | KEEP |
| classicube/classicube-room, classicube/classicube-agent .test | room protocol, action encoding | KEEP |
| game-agent/codex-relay, game-agent/game-agent .test | the relay's one destination and credentials; exit reason | KEEP |
| zero-ad/0ad-relay.test | room isolation and quotas | KEEP |
| local-llm/models.test | each model's files, licence and digest | KEEP |
| rts/rts-input, rts-launcher, rts-replay .test | inputs, credentials, replay | KEEP |
| rts/rts-export.test | tests a fixture of the paid live match (fixtures/rts-live.mjs) | KEEP; goes if the rts area drops that match |
| python/cpython, pi/tools, closed-source-agent, slopyard/gamedev .artifacts | what images must not or must ship | KEEP |

## Lines for files I may not edit

- `demos/run-browser-tests.mjs`, `longest`: take out `ocaml/test/fixpoint-browser.mjs` (gone),
  `libc-test/test/libc-test-browser.mjs`, `python/test/python-browser.mjs`,
  `llvm/test/llvm-browser.mjs`, `zig/test/zig-llvm-browser.mjs`, `go/test/go-browser.mjs`. Keep lean and rust.
- `test/amy-sessions.mjs`, `amyCases`: pass `browsers: ["chromium"]` to browserTest (the core area is
  adding that option). A package that installs alone is not the browser's claim. It halves every
  demo's amy test: about 50 s here, more in the other areas. slopyard's `after` step needs a look first.
- No recipe here names a test.
- `demos/gpu-window-list.test.mjs` fails in the tree now: `cher/test/cher-gpu-browser.mjs`, another
  area's new file, is not in `display` yet.

## To run

In a tree with the round's images, each 10 times alone, then once six side by side:

    for test in libc-test/test/libc-test ocaml/test/ocaml python/test/python python/test/python-data \
      lean/test/lean rust/test/rust rust/test/vendor-crates go/test/go zig/test/zig-llvm llvm/test/llvm \
      javascript/test/javascript javascript/test/janis-install javascript/test/amy cmake/test/cmake \
      emacs/test/emacs neovim/test/neovim neovim/test/amy tmux/test/tmux zsh/test/zsh; do
      for run in 1 2 3 4 5 6 7 8 9 10; do node demos/$test-browser.mjs || echo "FAILED $test $run"; done
    done
    node demos/pi/test/pi-browser.mjs   # imports rust-tools.mjs, which changed
    node --test 'demos/**/*.test.mjs'

libc-test once more with DOLLY_BROWSER=firefox: its list was last shown the same in both browsers by
the round's old test.

## Not sure

- libc-test: programs now run beside others, with /dev/null as standard input where they had the
  terminal, and the memory-filling tests of the two variants may meet. Upstream's sources show no
  shared path outside one program (`/testshm`), but a status could change: the first run says.
  The loop repeats the image's `libc-test` command; moving it into the recipe is cleaner at its next repin.
- python: the small Meson project has not been built inside Dolly; NumPy's build took the same path.
- go: `go get` and http.Get still use proxy.golang.org and sum.golang.org, so the network can fail
  this test. A fixture needs a module zip and a signed checksum database, or gives up that check.
  The merged Go program was not compiled: there is no Go on this machine.
- neovim: the VimResized autocommand is new; emacs and neovim keep one and two short sleeps before
  or after an interrupt, as before.
- One engine for each language: an engine's own regression in the other browser now shows only in the
  core suite (cpp, dso, threads, stack, process), not here.
