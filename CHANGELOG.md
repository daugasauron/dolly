# Changelog

## 0.1.12 (2026-12-27)

- Security: an `HTTP` row that ends in a path, such as `/wiki/*`, could admit a request for another path of
  the same server when that is a Java server such as Tomcat, which Jira and Confluence run on. Fixed for
  such servers; the address, the method and the key's own rights always held. A page built with 0.1.11 or earlier
  is fixed by building it again with this version. Until then, limit what the key itself may do.
- Security: in 0.1.11 and earlier a program could ask for a file just before you typed Enter or a space, which then opened
  the browser's file dialog, and a file chosen there went to the program. Now the page's upload dialog takes no key or
  press until half a second has passed without one, and no control in it has the focus; the page's question for a device does the same.
- `boot()` refuses an option, and a key of its `http` rules, that it does not know, and names it. Until now a misspelt one was
  passed over, which could leave a page that means to close its network open: `http: { rules }` without `policy`, or `pathprefix`.
  A relay no longer receives a header that a rule names as a credential unless the relay names it too, as `private-token`.
- Work saved in the browser with 0.1.11 does not open in 0.1.12. On the site it still opens at
  `/v0.1.11/`. A page of your own can start afresh with the old save's files (`recover` of `boot()`): its `/home`
  and `/workspace` are then in `/workspace/recovered-NAME`.
- 0.1.10 leaves the site: work saved with it, at `/v0.1.10/`, no longer opens there. 0.1.11 stays at `/v0.1.11/`.
- The front page is a program: Dolly draws it, with its cards, pictures and links. A terminal, Python and most other programs
  open there as windows of that same computer; a demo or a whole desktop opens in a window of the page, which can be moved, resized
  and closed. Where a browser does not run Dolly, or with `/?plain`, the same page is there in HTML.
- `boot()`: a link of `links` with an `open` function is opened by it when the user's own press led a program to ask for it.
- New demos, their programs built inside Dolly; each needs WebGPU:
  - `world`: a land that is twenty lines of C, to change and to fly over.
  - `gravity`: a city made of the source of the physics engine that holds it up: click a house to read it, shoot at it with Space, and what falls builds itself again.
  - `dominoes`: a hall of 6,952 dominoes and one push; walk about in it and set stones of your own.
  - `every-byte`: this computer from inside: a command's programs stand on the bytes of its files, and what they pass on is seen to travel.
  - `gorge`: six worlds to walk through, made by the graphics card from one function each; none of their shapes is downloaded.
  - `rise`: Git, Lua, QuickJS, Ninja, zstd or jq as a city whose houses rise while its files are compiled; then try what was built.
  - `shakira`: a house whose rooms hold your windows, with programs in them.
- `pi-local` opens at once and holds no model: Pi shows a few that run on your graphics card, with their size and the
  memory they need, and downloads the one you choose. `/local` changes the model and how much it keeps in mind, 32,768
  tokens where the card has the room (16,384 before).
- `tina-mojo`: draw triangles on the graphics card from a Mojo program, in a window or on the page; `man tina-mojo` begins
  with an example.
- `pi-durable` gives an agent work that goes on after a crash or a closed tab. `amy install pi-durable`.
- The page's own dialogs (save, upload, a program's question for a device, the list of saves) share one look in Dolly's
  colours or your page's, and ask in place of the browser's prompts. The save dialog was black on dark in a page that
  set no text colour.
- A file dropped on Dolly goes into the sandbox: into `/workspace`, or to the program that waits for one in the upload
  dialog. Several at once too; a name that is taken gets a number. The image needs `upload@0` and the `upload` command.
- On a phone, `Save` in the row of buttons below an image keeps the session, as `Ctrl+Shift+S` does.
- A build at `/custom/` no longer ends with `Quota exceeded` where the browser has little room left for the site: old
  built images make room, and else the image is held in memory.
- `docs/sandbox.md` alone leads to a sandbox of your own: it has every step, a complete example, and what
  to do when something fails.
- `dolly-build init NAME TOOLS` in an empty folder makes the project's folder. `npm start` builds, serves and builds again
  after a change; `npm run check` starts the page in a browser and says whether it works.
- Where such a project's recipe has `snapshot@0`, its page has a line with `Save`: once, or after each answer if the person
  says so there. It says when it can't save, and after an update of Dolly it offers the last save's files.
- In such a project, lines typed while the agent still starts wait for it and are then given to it one after another.
- `--model NAME@URL` sets up a model at an address of your own: the row that admits it and the file that names it.
- Tools with an npm package of their own now also: `duckdb`, `typst`, `imagemagick`, `poppler`, `zip` and `npm`.
- `docs/product.md`: a sandbox inside your own product, with its frame, keys, saves and updates.
- A guide to a workspace for a company, written for its coding agent: `docs/company.md`, also in the npm
  packages. It covers the recipe, a gateway that holds the keys, sign-in, the services and a check of the
  result. Four examples, engineering, support, finance and people, and skills for GitHub, GitLab, Jira,
  Confluence, Slack and Teams are in `demos/company`.
- The guide's gateway names a list's next page (the `Link` header, as GitHub sends it) by its own address, so a
  client that follows it stays with the gateway.
- `dolly-build init` admits no public model provider unless `--model NAME` names one: a row admits an
  address, not whose account is used there. Projects that exist keep their rows. `add` installs the
  packages that the recipe's rows name.
- `dolly-build` puts Dolly, the image's index and the modules a site's pages start into a folder named by a digest of
  its contents, and writes that name into the pages: a browser that kept files of the last version never mixes two.
  The image's data stays in `image/dist/packs/`, and all else of `public/` where it was. A page stays as it is
  written; where a name in it would not be found any more, the build stops with what to write (`docs/npm.md`).
- `boot()`'s handle says in `recovered` which folder holds the files of the save it was to `recover`, once all are there.
- The guide's page and the example workspace save by themselves, can forget what they saved, and offer an
  older version's files. The page says a save is done once it is on the disk.
- New package `npm`: `npm install`, `ci`, `run`, `test`, `exec` and `npx` over Janis, and `node --test`.
  `janis-install` fills a project's own `node_modules` from its lock file, and reads a company's registry,
  scopes and tokens from `.npmrc`. mocha, jest 29, jasmine, tape and eslint start.
- cher: a window is resized by its edges and corners, dropped at an edge of the screen to take that half, and
  maximized by a double press on its title; windows side by side are resized together. A line of its
  configuration that it cannot read no longer ends the session.
- cher: a dialog of an X program, such as Save As, has the keyboard, and a dialog larger than the screen
  is brought inside it.
- Files (adele) shows what a file or a folder holds, scrolls, has a phone's sizes, and opens a file with the program
  a package names for it. The launcher (enya) takes the pointer and follows the screen's scale.
- The Mojo terminal sends a paste longer than 4096 bytes whole, scrolls by a drag on a phone, and shows the
  program's title.
- The example company's services escape the author of a comment and refuse requests from another site's page.
- Chrome: a program could fail to start, "could not allocate memory", when many were started at once. It now waits
  up to 5 seconds for the memory of programs that have just ended.
- Chrome with little memory for the page, as on a computer of about 6 GB: a program with threads could end the whole page
  as it started, 6 times in 30 where we forced it, also in 0.1.11. Its memory now leaves room for its threads.
- A browser without a GPU is reported to the program that asks for one, no longer at every start.
  The note goes at the first press anywhere, and the press reaches the program below it. `Ctrl+Shift+F` shows it
  again, with the way to enable WebGPU.
- WebKit: one cause of a start that stands still for ever is gone. Another is known and rare: where a demo keeps
  loading, load the page again. Both were measured in Playwright's WebKit on one PC, not in Safari.
- A start no longer stands still because the browser is slow to open its file storage, or never opens it: after 5
  seconds it goes on and downloads its files, also those the storage holds, until the storage opens. In Firefox on a
  busy computer we saw starts wait up to a minute. What remains: storage that opens and then stops answering still
  holds a start up, and without a network a start waits up to a minute for it.
- Ladybird no longer ends when two pages load at the same moment. Its tabs shared a table of style values that two of them could spoil;
  each tab has its own now.
- Ladybird: when pages in two tabs each asked a question, the second took the first's place, so an answer meant for one page
  could go to the other. Each question now keeps its own answer, shown one after another with its page. In 0.1.11 and
  earlier, answer no question whose page you don't see.
- GridCraft, WordCraft and DeckCraft ask before the first save over a file that would lose something, and name what: save a
  copy, save over it, or not. GridCraft keeps alternative texts, a sensitivity label and larger conditional formats.
- cyndi: known: two Stops pressed while Python still starts, just after the page opens, end Python. The next run starts it
  again, without what it held.
- Padu: known: it gives Pi 10 seconds to start, which a busy computer can exceed, and then says "Could not initialize Pi:
  get_state timed out". Send the prompt again; if that one fails too, once more. The folder need not be opened again.
- The house over the sea: known: what is typed right after `Edit`, before the editor has opened, works the viewer
  instead: it can open the file manager and a second editor on the same file. Wait until the editor shows the text.
- Programs behave more as on Linux, which can surprise one that relied on the difference: a name in `/dev`
  cannot be created (`EACCES`); a signal interrupts `accept`, `connect`, `send` and `receive` that wait (`EINTR`);
  a pipe is ready for writing only with 4096 bytes of room. `/proc/processes` says `waiting` of a process that waits.
- SciPy: threads that solved systems of equations at the same time could get wrong numbers, and no error said so, also in
  0.1.11. OpenBLAS now has its locks. Known: a program that uses SQLite from several threads can crash.
- On a full filesystem programs start again and files can be removed: files no longer fill the memory which that takes. A rename
  over a file that runs out of memory keeps the old file. `sort` takes options after its key.
- A child that starts its own session (`setsid`, Janis's `detached`) goes on when its parent ends. It runs until
  the page closes, or in an image build until the build's end.
- `nproc` and `sysconf` give the browser's number of processors. The page and the kernel must be of one build.
- `gpu@0`: up to 56 programs use the card, and one that compiles or waits no longer holds up the others. A
  program built for an earlier version's `gpu@0` is refused when it starts, with a message that says so.
- Taken out: the personas, Dollyfile Studio, the agents that played Seven Kingdoms and ClassiCube (both games
  stay), the deep hedger, Truck Town, Slopyard, Airtime, Voxel Flyover, Lantern Drift and the small game demos.
  Those that had a page on the site still open at `/v0.1.11/`; the recordings are at `/v0.1.11/agents/`.

## 0.1.11 (2026-12-23)

- The front page is the system itself: cher with a screen of applications, each fetched when it is
  opened, in windows with a title bar on a PC and one workspace each on a phone, where a swipe moves
  between them. The menu of every image is at `images/`.
- `workspace`: a coding agent in a window, not a terminal, which finds, installs and opens the
  programs a job needs beside it: a document, a spreadsheet, a browser. A company builds its own from
  npm packages, and its recipe says which model, Git, wiki and tracker the tab may reach
  (`demos/personas/workspace`).
- Pi GPUI and Padu, two windows for the Pi coding agent, run on cher as packages.
- iPhone: installing an application no longer runs out of memory, and a tall screen no longer ends cher.
- A package is installed only once its hash has been checked, and `amy` keeps the packages an image is
  made of.
- iPhone and iPad: Dolly runs in the WebKit of every iOS browser, which gives shared WebAssembly
  memory 16 GiB in all. A program without threads gets memory that grows as it is used; a
  threaded program's shared memory is capped by its address limit, which a child inherits and
  `prlimit --as=4G COMMAND` raises. On iOS the kernel takes 4 GiB and programs start with 512 MiB
  (`host/runtime/runtime.mjs`, or an embedding's `boot()`); elsewhere nothing changes.
  `/proc/memory` shows the budget, that room and each program's ceiling.
- cher, a window manager for the page, in Mojo: workspaces, a bar, and every command a key behind
  one leader, with a panel of them. Its programs: adele (files), enya (a launcher), the terminal,
  Ladybird, the package manager and an ImGui demo. Windows draw on the GPU and stay there, from
  input to screen in 26 ms in Firefox.
- cher on a phone: windows take the screen, the bar's workspaces are finger targets, and a held
  finger opens the panel.
- Dolly's own window system: aretha@0 for windows, tina for programs that open one, whitney for
  their toolkit. Ladybird runs on it without X, its videos full screen.
- Mojo's GPU package (`max`): Mojo programs run their kernels on the browser's WebGPU.
- The kernel no longer uses Emscripten: Dolly's own compiler builds it, with its own filesystem.
- The terminal is display@0's: it is laid over a session as it opens, and no image carries it.
- Packages: DuckDB, ImageMagick, Tesseract (English and Japanese), Typst, and sendmail over JMAP.
- `/local` runs large models from Hugging Face, checked by SHA-256, and resumes a broken
  download. llama.cpp 1.1.1 and Pi 1.10.0.
- amy-gui finds a package by name, or by category, and installs or opens it with Enter.
- On a phone: the keyboard, the missing keys, taps, a long press and two-finger zoom on the terminal
  and the desktop.
- Upgrades: ClassiCube 1.4.0, Blender 5.3.1, Lean 4.36.0, FFmpeg 9.1, GTK 4.24.2, Mesa 26.3.1,
  OCaml 5.5.2, Go 1.27.5, ripgrep 16 and others.
- Images build reproducibly, and a build rebuilds only the images whose inputs changed.
- A fifth persona: an interview, a stock service to review with Pi.
- Fixed: Firefox no longer stalls at boot; a program's GPU work ends at once when it exits in
  Firefox; a lost GPU device no longer ends a Chrome tab; composed text and characters beyond a US
  keyboard reach the shell again; CMake builds of threaded programs are threaded.

## 0.1.10 (2026-12-08)

- Dolly's own libc: upstream musl with a port to the process contract, in place of Emscripten's
  musl adapter. The catalog is built on it by the compiler it built, to a fixed point.
- GridCraft, WordCraft and DeckCraft, a spreadsheet, a word processor and a presentation app,
  built inside Dolly with upstream's release profile: on the page and on the desktop, in their
  dark theme, with copy and paste between them, Ghostty and the browser.
- cyndi, a Python workbench for exploring data, with `pip install` from PyPI. SciPy is a package.
- Faster: a cold start in 5 request rounds, not 12, with 54 KB of JSON, not 911 KB; one kernel
  call for a read that fills its buffer; a lookup as fast among 40,000 files as among ten.
- No hard-coded size limits: a file is as large as the filesystem holds, and a 4.48 GB model
  answers in Chrome, Firefox and Donna.
- The perimeter, tested against a hostile kernel: `packages@0` reads another directory only while
  `http@0` is on, a rebuild keeps the tab's HTTP policy, and an npm page switches host modules
  only if it gives `nena@0`; a rebuilt image runs only where it was built.
- On npm: GridCraft, WordCraft, DeckCraft, cyndi and Ladybird as images for sandboxes of one's own.
- Personas (`demos/personas`): four sandboxes of an agent at work, a coder, an office worker, a
  classroom's tutor and an analyst, each an npm project whose recipe sets all the agent may reach.
- New Ladybird bookmarks, each a site that loads whole through the broker.

## 0.1.9 (2026-12-01)

- Ladybird, built inside Dolly: alone on the page and on the X11 desktop through Qt.
- The desktop: X11 with IceWM, Ghostty, Ladybird, files and an editor, and amy-gui, which
  installs packages from tiles by category. GTK 3, GTK 4 and Qt for applications on X.
- True fullscreen for a window, `Ctrl+Alt+Shift+F`. Games on X take the pointer at a click;
  Xonotic and 0 A.D. draw on `gpu@0` into their X windows.
- Donna, Dolly's interface on wasmtime as a native host, and a package inside Dolly.
- Pi on the desktop (`pi-desktop`) works the X server's screen with the pointer and keys.
- The site opens on a choice of userspace: the command line, the desktop or Windows programs.
  All 250 packages are on the site.
- The page hands every image the browser's time zone.

## 0.1.8 (2026-11-21)

- Blender 5.3.0, built inside Dolly: its window on the page through a WebGPU backend, and
  `blender -b` with Cycles on the CPU.
- Voxel Flyover is a planet that can be left; Blender makes its flyer (`blender-flyover`).
- The deep hedger: an option-pricing model fitted to a live option chain on WebGPU.
- Dolly builds Rust's and Go's seeds itself, as it builds the C/C++ compiler's.
- Recipes are `DOLLY 8`: a package that did not change keeps its bytes from one version to the
  next.
- A recipe declares the requests its image may make (`HTTP` rows), which only narrow the page's
  policy.
- No Save button: `Ctrl+Shift+S` saves where `snapshot@0` is.

## 0.1.7 (2026-11-15)

- 0.1.6 with its npm packages fixed: npm refused a package name with the word "download" in it,
  so 0.1.6 did not install.
- Airtime's HUD takes no mouse event.
- The site's Content-Security-Policy covers v0.1.6 and later, so v0.1.4 and v0.1.5 boot again.

## 0.1.6 (2026-11-14)

- npm: `npx dolly-build init my-pi git python nvim` makes a sandboxed Pi agent of your own.
- Sessions: a save is the whole filesystem, up to 8 GiB, and opens with the server stopped.
- Godot 4.7.2, built inside Dolly, with its editor and a driver on `gpu@0`, and five games on it.
- Xonotic draws its walls on `gpu@0`.
- On X11, Godot's editor and PhotoCraft; `clipboard@0` copies and pastes with the browser.
- rclone keeps a session folder in step with one the machine serves.
- `console@0`: a host holds a terminal into a session. The core names no host module, and the
  ABI contracts are data (`dist/dolly-abi.json`).

## 0.1.5 (2026-11-07)

- npm: `npm install` is the only download, and `dolly-build` builds an image in the local
  browser.
- Lean 4.35 as a package.
- `html@0` and the `html` command: a page or form in a popup.
- `amy install` has `nena` enable the host modules a package needs.
- Python runs threads. Zig 0.17 and Ghostty 1.4.0.
- An image's packs stay in the browser: a second start downloads none of them again.
- Cloudflare serves the site; GitHub Pages is no longer deployed.

## 0.1.4 (2026-10-31)

- npm packages: `@daugasauron/dolly` and its `boot()`, a package per device host module, and
  two images.
- The runtime runs in a Worker.
- The seed's C/C++ compiler is the one the previous seed built inside Dolly.
- `exec` is part of the process contract: `cargo run` works.
- Go and OCaml 5.5 as packages.
- `stack@0` for deep recursion and `touch@0` for touch screens.
- The terminal reports the mouse and draws CJK and emoji; SDL2 plays sound through `audio@0`.

## 0.1.3 (2026-10-17)

- The site moves to slopshare.dev.
- Ghostty's GTK application, built by Zig inside Dolly, in an X11 window; X.Org's server with
  twm and xterm.
- Kitty graphics in the terminal: Pi shows images inline.
- `amy` installs many more packages, `tmux`, `zsh`, `sqlite`, `jq` and `zig` among them.
- `nena` enables and disables host modules while a session runs; `pty@0` for pseudo-terminals.
- The Mojo compiler, built inside Dolly.

## 0.1.2 (2026-10-11)

- Wine: GIMP 2.2 compiled from source against Winelib, a Command Prompt, NetSurf and Wine's file
  manager.
- `speech-to-text`: what the microphone hears, recognised in the page.
- `pi-phone`: Pi for a phone, with buttons and speech in place of a keyboard.
- Host modules `microphone@0` and `buttons@0`.
- On a touch screen a finger's drag scrolls the terminal and two fingers change the font's size.

## 0.1.1 (2026-10-10)

- Rust built inside Dolly from its pinned sources: `rustc`, its standard library and Cargo.
- Everything Rust is built by Cargo: ripgrep, fd and Codex among it.
- `wine`: Wine's own programs on a desktop with a Start menu; an x86-64 interpreter runs TinyCC.

## 0.1.0 (2026-10-08)

- The first versioned release: each version is served under its own path, `/` leads to the
  newest.
- LLVM, Clang and LLD build inside Dolly with Dolly's own `cc` and rebuild themselves
  identically.
- The C++ runtime is compiled from pinned source.
- Host modules `sockets@0` and `input@0`.
- `closed-source-agent`: Claude Code from npm, run unchanged with the user's own API key.
- `robots.txt` and `llms.txt` say what the site is and how to use it.
