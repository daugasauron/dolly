# Dolly

Here for a sandbox with a coding agent in it, in a web page of your own? Go to [A sandbox of your own](docs/sandbox.md).

> "So here's the GIMP running inside Chrome with Chrome inside Firefox."
>
> Gary Bernhardt, [The Birth & Death of JavaScript](https://www.destroyallsoftware.com/talks/the-birth-and-death-of-javascript), PyCon 2014

A POSIX-like userspace for wasm64 in a browser tab, built inside the tab from
upstream source: from a compiler seed, Dolly builds its shell, its tools, its
terminal and the next compiler. One sandbox, one network edge.

```mermaid
flowchart LR
  P["programs<br/>a private wasm64 memory each"] -- "one import" --> K["kernel<br/>files · processes · terminal"]
  K -- "host modules" --> B["page<br/>canvas · keys · HTTP broker"]
  B -- "policy" --> N(("network"))
```

What runs on it is the evidence ([demos](demos/README.md)): CPython, Git,
Emacs, Neovim, tmux, Rust, LLVM, Codex, Pi, Wine with GIMP, 0 A.D., Xonotic,
Godot, Ladybird.

## Try it

[slopshare.dev](https://slopshare.dev/): pick a program and it opens in a window
of the page. In a shell, `amy install NAME` adds a package.

## A sandbox of your own

A web page with a coding agent in it, the tools you choose, and no network but the addresses you list:

```sh
npx -y @daugasauron/dolly-build init my-agent git python --model anthropic
cd my-agent
npm start
```

[The guide](docs/sandbox.md) has every step, a complete example, what you can change and how to publish it.

## Build Dolly itself

```sh
npm ci && npm run build:runtime && npm run image -- default && npm run dev -- default
```

→ [development](docs/development.md)

## Docs

| | |
| --- | --- |
| [Architecture](docs/architecture.md) | The layers, boot, a system call |
| [Kernel](docs/kernel.md) | Files, descriptors, the terminal |
| [Processes](docs/process-model.md) | Spawn, signals, limits |
| [Host modules](docs/host-modules.md) | The bridges to the browser |
| [Browser boundary](docs/browser-boundary.md) | What a compromised guest can do |
| [Network](docs/http.md) | `http@0`, the policy, relays |
| [Display and input](docs/display.md) | The terminal, frames, keys |
| [GPU](docs/gpu.md), [audio](docs/audio.md) | WebGPU; sound in and out |
| [Slop](docs/slop.md) | The shell and the commands |
| [Dollyfile](docs/dollyfile.md) | Recipes and image builds |
| [Packages](docs/packages.md) | `amy`, and `nena` |
| [Sessions](docs/sessions.md) | Save, restore, upload, download |
| [A sandbox of your own](docs/sandbox.md) | A coding agent in a web page, step by step |
| [npm](docs/npm.md) | `boot()` and `dolly-build` |
| [In your product](docs/product.md) | A sandbox in a page of yours |
| [Company workspace](docs/company.md) | A workspace on your model and services |
| [Sources](docs/sources.md) | Pins, the seed, bootstrap exceptions |
| [Development](docs/development.md) | Build, test, release |
| [Machine contracts](abi/README.md) | Exact Wasm imports, exports, layouts |

Rules for contributors and agents: [AGENTS.md](AGENTS.md). Issues: [`tasks/`](tasks/README.md).

## Core images

Every image declares its role: an `APPLICATION` people open, a `TOOLCHAIN`
recipes build on, or a `PACKAGE` recipes and sessions install
([Dollyfile](docs/dollyfile.md#roles)).

- `default`: A shell, text tools, ps, curl, amy to install the rest, nena for host modules.
- `system`: `system-tools` with saved sessions (`snapshot@0`, `session-recover`).
- `system-tools`: Shell, display, Git, Make and POSIX tools.
- `system-build`: C/C++ compiler, headers and basic build tools.
- `zig-build`: Zig built from source by the C/C++ compiler; emits C.
- `ghostty-build`: Ghostty terminal build with Zig and its SDK.
- `core`: the shell `slop` and its core commands: `ls`, `cat`, `cp`, `tar`, `man`.
- `cc`: `cc` and `c++` with `ld`, `ar`, `make` and the headers and libraries they use.
- `amy`: `amy`, the package installer, and `dollyfile`, the recipe engine it runs.
- `dollyfile`: `dollyfile`, the recipe engine alone: an image to build `FROM`.
- `nena`: `nena`, which lists a session's host modules and enables or disables them.
- `kernel`: Dolly's kernel, built by its own compiler: the seed's (`dist/dolly.wasm`).
- `posix`: `grep`, `sed`, `sort`, `find`, `xargs`, `awk`, `sh` and other text tools.
- `git`: `git`, with `diff`, `patch` and `vi` for its messages.
- `git-http`: Git's HTTP and HTTPS remotes over the page's HTTP broker.
- `zlib`: zlib's headers and static library, for programs the `cc` package builds.
- `curl`: `curl` and libcurl, over the page's HTTP broker.
- `gzip`: `gzip`, which compresses and decompresses `.gz` files with zlib.
- `less`: `less`, the pager; Git and `man` page through it once it is installed.
- `vi`: Neatvi, a small `vi` and `ex` that needs no terminal database.
- `ninja`: `ninja` (Samurai), which Meson and CMake's Ninja generator build with.
- `mandoc`: `mandoc`, which formats man and mdoc pages as text, and `text-page`.
- `make`: GNU `make` alone, for rules that compile nothing; `cc` brings it too.
- `gnu-config`: `config.guess` and `config.sub` that know Dolly, for a `./configure`.
- `zig`: `zig` with its standard library; it emits C that the `cc` package compiles.
- `transfer`: `download` and `upload`, the page's file exchange.
- `href`: a link out of the page, which the page offers in a new tab.
- `clip`: `clip`, which copies its standard input to the page's clipboard.
- `html`: `html`, which shows an HTML page or form in a popup and prints what is sent.
- `libdolly-http`: the `http@0` module's header and client library; `curl` installs it.
- `libdolly-gpu`: the `gpu@0` module's header and client library.
- `libdolly-audio`: the `audio@0` module's header and client library.
- `libdolly-microphone`: the `microphone@0` module's header and client library.
- `libdolly-touch`: the `touch@0` module's header and client library.
- `libdolly-clipboard`: the `clipboard@0` module's header and client library.
- `libdolly-display`: the `display@0` module's header and client library.
- `libdolly-input`: the `input@0` module's header and client library.
- `libdolly-download`: the `download@0` module's header and client library.
- `libdolly-upload`: the `upload@0` module's header and client library.
- `libdolly-threads`: the `threads@0` module's header; `cc -pthread` links its client.
- `libdolly-aretha`: the `aretha@0` module's header, windows as files; tina is its client.
- `libdolly-nena`: the `nena@0` module's header and client library.
- `libdolly-packages`: the `packages@0` module's header and client library.
- `stack-wrap`: rewrites a `cc` program to recurse deeper than one browser stack (`stack@0`).
- `ps`: `ps`, which lists the processes: PID, parent, state and command line.
- `tzdata`: the world's time zones (IANA's database) in `/usr/share/zoneinfo`.
- `session-recover`: `session-recover`, which copies a saved session's files to a directory.
- `display`: the terminal: the Ghostty display plugin, its fonts and the termcap entry.
- `dolly-docs`: the platform's documents and machine contracts, in `/usr/share/doc/dolly`.

`core` installs `tzdata`, so every image with a shell has the time zones, and `TZ` is the browser's
zone, which the runtime hands every image as it does the clock. `mandoc`'s `text-page` formats
upstream's manual pages when a package is built.

[MIT](LICENSE), except files marked `GPL-2.0-or-later` (compiled into GPL
games) and `LGPL-2.1-or-later` (compiled into Wine). Upstream programs keep
their own [licences](docs/licences.md).
