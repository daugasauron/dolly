# Dolly

Here for a sandbox with a coding agent in it, in a web page of your own? Go to [A sandbox of your own](#a-sandbox-of-your-own).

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

A web page with a coding agent ([Pi](https://pi.dev)) in it, the tools you choose, and no network but the
addresses you list. Everything runs in the browser tab; the page is static files, for any web server.

To build it you need [Node](https://nodejs.org) 22 or later and Chrome (without it: [Troubles](#troubles)). To
open the finished page, Chrome or Firefox does; Safari itself has not been tried. An open sandbox with Python takes
about 0.8 GB of memory; an iPhone gives a page less, so larger tools may fail there.

```sh
npx -y @daugasauron/dolly-build init my-agent git python --model anthropic
cd my-agent
npm start
```

The first command makes the folder `my-agent` and touches nothing outside it. `npm start` builds the sandbox,
prints the requests it may make, serves it at http://127.0.0.1:8080/, and builds it again when you change a file.
Open that address: Pi starts in a terminal and says what to do next. Without a key that is `/login`: choose the
provider, paste an API key, then ask for something. Ctrl+D leaves Pi for a shell, `/network` lists where it may go.

The three changes most people want first, made in `my-agent` while `npm start` runs:

- Another program: `npx dolly-build add my-agent sqlite`
- Your own files: put them in `public/workspace/`; the agent finds them in `/workspace`
- Another model: `npx dolly-build add my-agent --model openai`, or [one at an address of your own](#a-complete-example)

`git` and `python` are tools: `npx -y @daugasauron/dolly-build init` with no name lists all there are, each with a
line on what it is. `--model` also takes `openai`, `google`, `openrouter`, `mistral` and others; a wrong name
prints them all.

Before you put work in it:

- **Nothing in the page is secret.** Whoever opens it can read every file of it: your instructions, the recipe,
  the workspace. So no key belongs there, and the build stops at one it recognizes. A key typed into `/login`
  stays in that browser tab and is gone when it closes; the agent, and whatever it runs, can read it there and
  send it to any address on your list.
- **An address you allow is not an account you allow.** The sandbox can send what it knows to any address on
  your list, under anyone's key. A hostile document could have the agent send your files to the attacker's own
  account at the same model provider. For work that matters, allow one gateway of your own.
- **What the agent changes is gone when the tab closes**, unless the page has [Save](#keep-the-work): one line in the
  recipe. Or ask the agent to `download` a file you want to keep.
- **Private files do not belong in `public/`.** Start without them and let the person `upload` them, or keep the page
  on your own computer or behind a sign-in.

### If you are an agent reading this for somebody

Ask the person four things, and take the default where they have no wish:

1. A name: lowercase letters, digits and dashes.
2. Which model: a public provider (`--model anthropic`), or the model's id at an address of their own
   (`--model our-model@https://llm.example.com/v1`).
3. Which other addresses the sandbox may ask, and whether it only reads there (`GET`). Default: none.
4. What the agent in it is for, and which files it starts with. These become its instructions and `public/workspace/`.

Never ask for a key, and never write one into a file, not even an example's: the person types it into the page, or
their gateway holds it. Never add an address they did not name.

Then run these, with their name, tools and model:

```sh
npx -y @daugasauron/dolly-build init my-agent git sqlite --model anthropic
cd my-agent
```

`init` writes every file, the recipe and `package.json` among them: do not write those yourself. Change its files, as
the example below does, and check your work:

```sh
npm run build
npm run check
```

Both end by themselves, with 0 if all is well and otherwise with a message.
`npm run check` opens the finished page in a browser without a window and prints its first screen. With a model
that needs no key in the page, `npm run check -- --ask "Which files are in your workspace?"` has the agent answer,
and fails if it does not; whether the answer is right, read yourself. `npm start` does not end; leave it to the
person, with the address it prints.

### A complete example

A sandbox that writes release notes, on a company's own model, which may read one API besides:

```sh
npx -y @daugasauron/dolly-build init release-notes git jq --model our-model@https://llm.example.com/v1
cd release-notes
```

`--model ID@ADDRESS` is a model of your own: its id, and an address that speaks OpenAI's chat completions (vLLM,
LiteLLM, Ollama, a gateway of your own), also `http://127.0.0.1:PORT/v1` for a page you open on the same computer.
`init` writes both things it needs: the `HTTP` row that allows the address, and `public/agent/models.json`, which
names the model. Keep that file: without it no model is asked. Its `apiKey` is only a filler, but the agent needs the
line; everyone who opens the page can read it, so let your gateway hold the real key.

Three files. The agent's instructions, in `public/agent/AGENTS.md`:

```md public/agent/AGENTS.md
You write the release notes of Kestrel, a mail program. One line a change, in plain words,
what the user notices first. The changes are in /workspace/CHANGES.txt.
```

A skill, which the agent reads when its description fits the task, in `public/skills/kestrel-api/SKILL.md`:

```md public/skills/kestrel-api/SKILL.md
---
name: kestrel-api
description: Kestrel's versions and their dates. Read it before you name a version.
---
`curl -s https://api.example.com/v1/releases | jq -r '.[0].version'` prints the newest version.
```

A file to work on, in `public/workspace/`, which is `/workspace` in the sandbox:

```txt public/workspace/CHANGES.txt
drafts: keep them when the network goes (#412)
search: finds words with accents (#418)
```

Then what else it may ask, in `Dollyfile-release-notes`, on a line of its own above the first `INSTALL`:

```Dollyfile
HTTP GET https://api.example.com/v1/*
```

`npm start`, open the address, and ask: "Write the notes of the next version." Put your own two addresses in.

### What you can change

Leave `npm start` running and change a file: it builds again and says when to reload the page.

| Files | Read | After a change |
| --- | --- | --- |
| `public/`: instructions, model, skills, workspace, the page | each time the page loads | copied in about a second; a tab that is open keeps the old ones until it reloads |
| `Dollyfile-my-agent`, the recipe: addresses, tools, what starts | when the image is built | the image is built again, a minute or so |

| What | Where |
| --- | --- |
| Instructions | `public/agent/AGENTS.md` |
| Skills | `public/skills/NAME/SKILL.md`, and files beside it; in the sandbox `~/.pi/agent/skills/NAME/` |
| A model of your own | `npx dolly-build add my-agent --model ID@ADDRESS` writes `public/agent/models.json` and the `HTTP` row. For another protocol change both: `"api"` may also be `openai-responses`, `anthropic-messages` or `google-generative-ai` |
| Where it may go | `HTTP GET POST https://api.example.com/v1/* authorization` in the recipe: the methods, the address (a last `/*` means every path below it), and the key headers that may go along |
| A command of your own | in the recipe, below `todo`, which shows how: a script, or [a program in C](#more) |
| A picture for the visitor | the agent opens a PNG with its `read` tool (say so in `AGENTS.md`), and it stands in the conversation. To save it, ask the agent to `download` it |
| A file of yours in the image | `SOURCE ./boats.txt /usr/share/boats.txt` in the recipe, and `FILE /usr/share/boats.txt` to keep it |
| What starts | `FILE /etc/dolly/init.slop` in the recipe: Pi, then a shell |
| The first words a visitor sees | `start` in `public/agent/extensions/sandbox.js`; Pi's settings are in `public/agent/settings.json` |
| Colours, title, icon | `public/theme.json`, `public/index.html`, `public/icon.svg` |
| A new version of Dolly | `npm install --save-exact @daugasauron/dolly-build@latest`, then `npx dolly-build add my-agent` |

Tools people add first: `git`, `git-http` (clone, fetch and push over HTTPS), `python` (with pip), `numpy`, `pandas`,
`matplotlib`, `openpyxl`, `sqlite`, `jq`, `janis` (Node-compatible JavaScript) with `janis-install`, `cc` (C and
C++), `nvim`, `tmux`, `less`, `poppler` (reads PDFs).

### Publish it

- `npm run build`, then copy `site/` to any web server with `https://`, at its root or in a folder.
- The model's address must be one your visitors reach: with `127.0.0.1` it is their own computer.
- To publish again, copy `site/` over the old one. Whoever has it open notices nothing until they reload. A folder
  named by 16 letters and digits that is no longer in `site/` may go once no tab from before is open.
- To show it inside another page, that page must send [two headers](docs/product.md#put-it-into-your-page), which a
  plain web server does not: there, link to it. `init` also writes a GitHub workflow that builds it.
- After a click on something of your own beside the terminal, a click into the terminal gives it the keys back; from
  your code, `document.querySelector("#keyboard").focus()`.
- A phone has some 45 characters to a line, and a row with Esc, Tab, Ctrl and arrows: let your commands print short lines.

### Keep the work

Put `REQUIRES HOST snapshot@0` into the recipe, below the other `REQUIRES` lines. The page then has a line with Save:

- Nothing is saved until the person presses Save. The page then says what a save holds (all there is, a key given
  with `/login` too, not encrypted, in that browser), and asks: once, or after each answer. Both can be undone there.
- To have it ask at the start, write `<footer id="saves" data-ask hidden>` in `public/index.html`.
- A save takes some seconds, on a busy PC most of a minute; what closes before "Saved" is lost.
- The plain address opens the last save, files and conversation; "Start afresh" is beside Save.
- After you publish a new version, a save still opens the old one. The page says so, and one click brings the files,
  not the conversation, into the new one, in `/workspace/recovered-NAME`; a key typed into `/login` can be among
  them. After a new version of Dolly the page does that by itself.

### More

**Be asked before a request goes out.** Put this into `public/main.mjs`, above `const { boot }`, with your model's
address. The page asks, so nothing in the sandbox can answer for you. Each host still needs its `HTTP` row, by its
exact name: what has no row is refused, not asked:

```js
const send = globalThis.fetch;
globalThis.fetch = async (address, options) => {
  const { href, origin } = new URL(address, location.href);
  const free = origin === location.origin || href.startsWith("https://llm.example.com/");
  if (free || confirm(`May the sandbox ask ${options.method} ${href}?`)) return send(address, options);
  return new Response("The person refused this request.\n", { status: 403 });
};
```

**A program of your own in C or C++.** `npx dolly-build add my-agent cc`, `tide.c` beside the recipe, and in it, below
`todo`:

```Dollyfile
SOURCE ./tide.c /tmp/tide.c
SLOP cc /tmp/tide.c -lm -o /usr/bin/tide
EXPORTS TOOL tide
```

The compiler is then half of what a visitor downloads (27 of 56 MB). To leave it out, type `! download /usr/bin/tide`
in the page, put that file beside the recipe, write `SOURCE ./tide /usr/bin/tide` for the first two lines, and take
out the `INSTALL` row of `cc`. After a new version of Dolly, compile it again.

### What it can and cannot do

- **It cannot reach your computer.** The agent's files, programs and commands live in the tab's memory. Ask it to
  `upload` or `download` a file: you pick the one it gets, and click to save. In the shell `upload FOLDER`, the folder
  it goes to, and `download FILE` do the same; an upload never replaces a file.
- **It asks only the addresses of the `HTTP` rows.** The page checks each request outside the sandbox, and shows
  what it refused. That holds even if everything in the sandbox is hostile.
- **Instructions and skills are advice**, not a limit. The `HTTP` rows are the limit.
- **A build is trusted.** The recipe's steps run in the sandbox too, but may ask any address your computer reaches.
- **It is not Linux.** The programs are built for Dolly: no `apt`, no Docker, no Linux binaries, no servers that
  listen, no sockets but HTTP(S). `sed` has no `-i`, `grep` no `-r` (`rg` is there). Pure Python packages install with
  `pip` where a row admits the index.
- **The sites it asks must allow it.** A browser reads only answers with CORS headers, so an API of yours must
  send them (below). Many public sites, Git hosts among them, do not.

### Troubles

| What you see | What to do |
| --- | --- |
| `a browser is not installed` | Install Chrome, or `npx playwright-core install chromium-headless-shell` |
| `the browser cannot start its OS sandbox` (often in a container) | `npm start -- --no-browser-sandbox`; `npm run build` and `npm run check` take it too |
| `port 8080 is taken` | `npm start -- 8081` |
| `The HTTP policy refused GET https://...` in the page | The recipe has no `HTTP` row for that method and address |
| Enter does nothing, after a long `!` command typed while the page started | The next lines wait for its end. Escape ends it, and they go on; Ctrl+C drops them |
| Pi: `Connection error`, and nothing refused in the page | The address does not answer, or without CORS headers. It must send `Access-Control-Allow-Origin` with the page's origin, and answer `OPTIONS` with `Access-Control-Allow-Headers: authorization, content-type` |
| `No API key yet`, `No model yet` | `/login`; or what the sentence says; or `public/agent/models.json` is missing |
| `... looks like a key` | A file everyone could read holds one: take it out, and give it with `/login` or to your gateway |
| `cross-origin isolation is required` | Open the page over `https://`, or at `127.0.0.1` or `localhost` |

More: [Dolly from npm](docs/npm.md) (the site's files, CI, packages a session installs itself),
[a workspace for your company](docs/company.md) (a gateway that holds the keys, sign-in, Jira, Git, chat),
[a sandbox in your product](docs/product.md) (the frame, who decides what goes out, keys, saves, updates),
[an existing image in your own page](docs/embedding.md).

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
