# Dollyfile 8

A Dollyfile is an ordered recipe that `/bin/dollyfile`
([`dollyfile.c`](../programs/dollyfile.c)) executes inside Wasm to build an image.
The page reads the recipe ([`dollyfile-view.mjs`](../site/dollyfile-view.mjs),
the language's one parser) and gives the engine its rows, the words of each
line, in `/etc/dolly/recipe.rows`: the engine parses no recipe text. The rows
are the engine's input contract: NUL-terminated fields, first `DOLLY 8` and
the SHA-256 of the recipe's text, then for each later line `LINE COUNT` and
that many fields, the directive first (a `FILE`'s body and a `SLOP` command
are one field each). A host that builds images gives the engine
these rows, whichever parser made them.
A recipe declares its role on its second line: an `APPLICATION` that people
open, a `TOOLCHAIN` that other recipes build on, or a `PACKAGE` that recipes
and sessions install. Steps share one filesystem and environment and run in
order.

```text
DOLLY 8
PACKAGE example
REQUIRES HOST runtime@0

FROM /Dollyfile-system <sha256>
FILE /tmp/example.c
    #include <stdio.h>
    int main(void) { puts("hello"); }
SLOP cc /tmp/example.c -o /usr/bin/example
EXPORTS TOOL example
```

```text
DOLLY 8
APPLICATION example-app
REQUIRES HOST runtime@0
REQUIRES HOST display@0
REQUIRES HOST input@0

INSTALL /Dollyfile-core <sha256>
INSTALL /Dollyfile-posix <sha256>
INSTALL /Dollyfile-display <sha256>
INSTALL /demos/example/Dollyfile-example <sha256>

FILE /etc/dolly/init.slop
    /bin/foreground /usr/bin/example
    /bin/foreground -i /bin/slop
ENTRY /bin/foreground -i /bin/slop /etc/dolly/init.slop
```

Recipes name every image and file they read with its SHA-256. A file the
site publishes is a site path, `/PATH`: the file's checkout path from the
site's root. Core recipes are at the top level, demo recipes in
`demos/DEMO/` ([`recipe-files.mjs`](../scripts/recipe-files.mjs)), headers in
`include/dolly/` and `host/MODULE/`, prepared sources in `dist/static/`. No
recipe names a host or a version: a page serves its own files wherever it is
mounted (the public site mounts each version at `/vX.Y.Z/`), and the pin, not
the path, says which bytes a row means. A recipe and the image built from it
are therefore the same bytes in every version that does not change them, and
a version change rebuilds nothing. `DOLLY 7` wrote the version into every
site path (`/v0.1.7/Dollyfile-system`), which made each release a new text
and a new pin for every recipe and a rebuild of every image.

## Text

- UTF-8, at most 128 KiB, no NUL. Lines end at LF, CRLF or CR.
- A `#` that starts an unquoted, unescaped word begins a comment to end of line.
- After comments and trailing blanks are removed, a trailing `\` joins the next
  physical line with one space. An empty or comment-only line ends the
  continuation; a continuation on the last line is an error. Joined lines are at
  most 64 KiB.
- Words split on ASCII whitespace. `'…'` is literal. Inside `"…"`, `\` escapes
  only `$`, `` ` ``, `"` and `\`. Elsewhere `\` escapes the next character.
  Unclosed quotes are errors. Values are literal: expansion happens only inside
  `SLOP`.
- The first declaration is `DOLLY 8`, the second the role and name.
- `FILE /path` may be followed by a body: the following lines that start with
  four spaces, which are removed; each line ends with LF. A blank body line needs
  the four spaces; tabs do not count. Body text is literal.

## Roles and names

| Role | Opened by | Imported by | ENTRY | Keeps |
| --- | --- | --- | --- | --- |
| `APPLICATION name` | people, at `/name/` | `FROM` | required, last | its base and everything it declares |
| `TOOLCHAIN name` | people, when it has ENTRY | `FROM` | optional, last | its base and everything it declares |
| `PACKAGE name` | nobody | `INSTALL`, `USE` | none | only what it declares |

- `COPY` takes files out of an image of any role.
- Names match `[a-z][a-z0-9]*(-[a-z0-9]+|\.[0-9]+)*` and are at most 32 bytes: a
  dot starts a run of version digits (`qwen3.5-2b`, `python3.14`), so a
  documentation copy such as `Dollyfile-example.txt` is never a recipe.
- A recipe is the file `Dollyfile-NAME` (`Dollyfile` for `default`); the site
  path that imports it must name that file.
- Catalog convention: a package has the plain name a person types, its
  command (`pi`, `mojo`, `nvim`) or the product (`ripgrep`, `python`,
  `sdl2`); toolchains are `family-variant`
  (`rust-sdk`, `cmake-build`, `pi-runtime`); versions go in the family
  (`qwen3.5-2b`). An application that opens into a package takes another
  name: what the image adds (`pi-agent`, `mojo-gpu`) or the product's
  longer name (`neovim`, `gnu-emacs`). The
  start page lists images in groups by role, each group by name.
- `/etc/dolly/recipes/` retains every recipe an image was built from, by file
  name; `/etc/dolly/Dollyfile` is the image's own.

## Declarations

| Declaration | Meaning |
| --- | --- |
| `DOLLY 8` | Language version. |
| `APPLICATION name`, `TOOLCHAIN name`, `PACKAGE name` | Role and name. |
| `REQUIRES HOST name@abi` | The image uses this host module when it runs. |
| `HTTP METHOD… URL [HEADER…]` | A request the image may make when it runs; with one, it may make no other ([below](#the-images-network)). |
| `FROM RECIPE SHA256` | First operation: start from a completed application or toolchain. An application or toolchain keeps the base; a package is only built in it. |
| `INSTALL RECIPE SHA256` | Import a completed package, after the packages its recipe installs: files, exports and environment. An application or toolchain keeps it; a package keeps nothing and records the row for whoever installs it. |
| `USE RECIPE SHA256` | In a package: `INSTALL` for this build alone, recorded nowhere. |
| `COPY RECIPE SHA256 SOURCE DESTINATION` | Copy a retained file or tree out of a completed image. |
| `SOURCE LOCATION SHA256 DESTINATION` | Download a file. |
| `RUN [CWD /directory] /program [word…]` | Run a program; failure stops the build. |
| `SLOP [CWD /directory] command…` | `RUN /bin/slop -e -c command`. |
| `FILE /path` | Write the body, if any, and retain the file. |
| `FOLDER /path` | Retain the directory and the members it has at this row. |
| `EXPORTS TYPE name …` | Offer an object when the recipe finishes. |
| `REQUIRES TOOL\|LIB\|HEADER name` | Assert that an object is available here. |
| `ENTRY /program [word…]` | Last declaration: the program the image runs when opened. |

- Paths are absolute and normalized: no trailing `/`, `//`, `.`, `..`,
  backslash, CR or LF; under 4096 bytes. Only `COPY` paths and `CWD` may be
  `/`.
- A site path is `/` and a normalized path, with
  no query, fragment, whitespace or `\`. `RECIPE` is a site path that names
  `Dollyfile` or `Dollyfile-name`. `LOCATION` is a site path, or a file of
  another site: an absolute `http(s)://` URL with a host, no fragment and no
  whitespace or `\`.
- `SHA256` is 64 lowercase hex digits of the exact referenced bytes.
  `node scripts/update-recipe-pins.mjs` refreshes recipe pins (`--sources`
  also the pins of the site's prepared sources).
- Pins stay inline and cascade: each pin covers everything the referenced
  recipe pins, so a change anywhere changes the hash of every recipe that
  depends on it and rebuilds those images. That is intended: every image is
  completely replicable from its recipe chain.
- Never retained: `/tmp`. `FILE` may write scratch under `/tmp/`; `FOLDER`,
  exports and `COPY` destinations may not. Retention is explicit, so a recipe
  keeps credentials or sessions only by naming them. `/workspace`, where ENTRY
  starts, is retained as any path is: `FILE /workspace/AGENTS.md` is there when
  Pi starts.

## Execution

- `RUN` spawns the program with the following words as its arguments, in `/`
  or `CWD`, with stdin `/dev/null`: no shell and no expansion. The words follow
  the ENTRY limits. The program must exist by then. A root build that
  `INSTALL`s the `dollyfile` package runs that package's engine, as a `FROM`
  build runs its base's, and has what its rows installed; any other has only
  the seed compiler, `/usr/libexec/dolly/process-bin/compiler
  --dolly-toolchain-mode=c`, until it compiles Slop and the compiler front ends
  ([`Dollyfile-system-build`](../Dollyfile-system-build)).
- `SLOP` runs `/bin/slop -e -c COMMAND`, keeping the command's quoting. Each
  `SLOP` is a new shell: use `CWD` and `EXPORTS ENV` instead of `cd` and
  assignments. A `SLOP` step before the recipe has `/bin/slop` fails, naming
  the line; the language defines the dependency, so `REQUIRES TOOL slop` is an
  error.
- `FROM` restores the image's retained files, environment and exports, not its
  ENTRY or host requirements. An application or toolchain keeps all of it. A
  package keeps none of it: the base is only the environment the package is
  built in. The build runs the base's `/bin/dollyfile`.
- A recipe without `FROM` starts from nothing and keeps only what it installs
  and declares: `default` is `core`, `posix`, `display`, `amy`, `nena`,
  `transfer`, `ps`, its start-up script and an ENTRY, with no compiler and no HTTP client. It opens, and `amy` installs
  into it, but it is not a base to compile on: `FROM` a toolchain for that.
  Every application of the catalog is built so
  ([`lint-dollyfiles.mjs`](../scripts/lint-dollyfiles.mjs) refuses one with
  `FROM`): it installs `core`, `posix`, `display` and the packages of what it
  is for, and a program it builds for itself is a package first.
- `INSTALL` restores a package's retained files, applies and exports its
  environment and exports its objects. It may appear anywhere and names only a
  package. A package holds its own files and names the packages its recipe
  installs: its `INSTALL` rows, which its record keeps. Whoever installs it,
  a recipe or a session, installs those rows first, each from its own
  snapshot, and skips a row its own record holds. In a package's recipe
  `INSTALL` therefore keeps nothing: the installed files, environment and
  exports serve the build. It imports the package's contents, not the files that describe the
  package image (`/etc/dolly/Dollyfile`, `artifact`, `environment`, `image`,
  `image.manifest`, `recipes.lock`). The package's `REQUIRES HOST` lines must
  all be declared by the installing recipe, or the row fails naming the missing
  line before it changes a file. A package built from another release of the
  same recipe fails the install: an image carries one pin per recipe.
- `INSTALL` records its row in `/etc/dolly/installed`, after the rows of the
  packages the package itself installed: the record lists the packages an
  image or session holds. It holds a recipe at one pin: an `INSTALL` of a
  recipe it holds at another pin fails, naming the recipe, in a session as
  in a build. Where the row is kept, its files are listed in
  `/etc/dolly/files/NAME` (below).
- `USE` is a package recipe's `INSTALL` of what only its build needs, such as
  a library its program links statically or the tools that build it: the
  package and the ones its record names are installed as by `INSTALL`, and
  nothing of them is recorded, so whoever installs this package does not get
  them. `INSTALL` skips a row this build used. A build holds a recipe at one
  pin, whichever rows name it. The used package's `REQUIRES HOST`
  lines are its own: the build may use them, the image does not declare them.
- `COPY` merges directories, replaces files and fails on a missing source; it
  imports no environment, exports or host requirements. Imported images are
  earlier builds of at most 2 GiB and 100,000 retained paths; an image cannot
  share a name with one it imports.
- `SOURCE` takes the file the page hands the build for the row (a site path's
  from the image directory, a URL's fetched under the page's HTTP policy),
  creates parent directories and replaces `DESTINATION` only after the digest
  matches. Its file is not retained by itself. The engine fetches nothing.
- Where bytes come from never changes a recipe or its identity; pins cover
  content. A site path names the page's own copy of a file its release
  publishes, so the domain, a site under a path prefix, `npm run serve`, the
  test server and image builds all build from their own files, an unpublished
  checkout included. The page grants exactly those files to builds
  ([HTTP](http.md)); URLs are external and pass only if the embedding's HTTP
  policy allows them. A recipe never grants itself network access. Upstream hosts
  often send no CORS headers, so upstream archives are staged and published
  by the site ([sources](sources.md#pins-and-identity)). `dolly-build` lets a
  build's steps reach any host, through Node (`docs/embedding.md`), so
  `SLOP pip install NAME` works there; what a step fetches is not part of the
  image's identity, and the same recipe reuses its image.
- `EXPORTS ENV NAME VALUE` sets the variable now. Final values are stored in the image.

## Exports, assertions and retention

| Export | Object |
| --- | --- |
| `EXPORTS TOOL name` | The command `name` on `PATH` when the recipe finishes. |
| `EXPORTS FILE name /path`, `EXPORTS LIB name /path` | A regular file. |
| `EXPORTS FOLDER name /path` | A directory and its members. |
| `EXPORTS HEADER name /path` | A file or directory. |
| `EXPORTS ENV NAME VALUE` | An environment variable. |

- ENV names match `[A-Za-z_][A-Za-z0-9_]*`; other names match
  `[A-Za-z][A-Za-z0-9._+-]*` or are `[`; at most 128 bytes.
- Objects are captured when their recipe finishes, so an export may precede its
  files; a repeated export of the same type and name replaces the earlier one,
  and a recipe's own exports win over imported ones wherever they appear.
- An application or toolchain exports its own objects, those of the packages
  it installs and those of its base; a package exports its own. An image
  retains every object it exports.
- `REQUIRES TOOL` checks `PATH`, `LIB` and `HEADER` an earlier visible export
  of that kind: the recipe's own, a package's or the base's.
- The image keeps only `FILE` and `FOLDER` paths, exported objects, `FROM`,
  `INSTALL` and `COPY` results, and its recipes; a package keeps `COPY`
  results and neither of the other two. Scratch needs no cleanup. ENTRY
  and RUN have at most 256 words of at most 4096 bytes and a record of at most
  64 KiB.

## Host requirements

- `REQUIRES HOST name@abi` describes running the image: a module name of at
  most 31 bytes (`[a-z][a-z0-9-]*`) and a revision 0–65535, at most 64 per
  image, one revision each. They follow the role line, before every other
  declaration, as the image's manifest.
- They are never inherited: `FROM`, `INSTALL`, `USE` and `COPY` carry none into the
  consumer and nothing is derived. The image's own recipe is the complete list.
  Every image and package declares the runtime it is built on (`runtime@0`:
  the kernel, the process ABI and the image format,
  [host modules](../host/README.md)). A package also declares the modules its
  programs need, a library or compiler those every program built with it needs
  (`sdl2`: `display@0`, `input@0`, `audio@0` and `touch@0`; `rust`: `dso@0`
  and `threads@0`; `cc`: none);
  `INSTALL` checks that the installing recipe declares them too.
- Sealing checks every retained executable: a `dolly.host` record naming a
  module the recipe does not declare fails the build, naming the file and the
  `REQUIRES HOST` line to add. Build steps may use the build host's modules,
  the recipe's declared ones and those of the images the build reads; calls
  to one the build host does not enable return `ENOSYS`.
- At run time the image may use only its declared modules: boot fails if the
  embedding lacks one, and the loader refuses an executable whose stamped
  module is not declared. Requirements grant nothing: the embedding enables
  modules and the HTTP broker decides network access
  ([browser boundary](browser-boundary.md)), which the image's `HTTP` rows
  narrow. An application declares the
  kernel, the terminal (`display@0`, `input@0`), the session's save
  (`snapshot@0`) and what its packages need: `gnu-emacs` the first four,
  `tmux-panes` also `pty@0`, `sockets@0` and `amy`'s `packages@0`. `default` declares no module for a package it does not hold:
  where an image declares `nena@0`, `amy install` has `nena` enable what a
  package needs beyond the image's list (`python` loads modules, `dso@0`;
  every SDL2 program records `touch@0` and `audio@0`). A terminal draws with `display@0` and reads keys
  with `input@0`; the `display` package asks only for the first, so an image
  may show one without reading.
- Linked client libraries (`-ldolly-gpu`, `-ldolly-audio`) stamp their module
  and its ABI digest into the executable's `dolly.host` section; loading fails
  for an unknown module or a different layout. Calling a disabled module
  returns `ENOSYS`. `-pthread` programs need `REQUIRES HOST threads@0`,
  `-rdynamic` programs and FFI callers `dso@0`
  ([process model](process-model.md#threads-dsos-and-ffi)), programs linked
  with `-ldolly-sockets` `sockets@0`
  ([local sockets](process-model.md#local-sockets)).

## The image's network

```text
HTTP POST https://openrouter.ai/api/v1/chat/completions authorization
HTTP GET HEAD https://pypi.org/simple/*
```

- An `HTTP` row is a rule of the page's [HTTP policy](http.md#policy): its
  methods, an origin and a path, a final `/*` for every path under it, and the
  headers beyond an ordinary request's that may go with it, such as the one
  that carries a key. The URL is written as the page compares it: no user,
  query or fragment, nothing a URL parser would change. The parser checks each
  row with the page's own normalization, so an invalid one fails the recipe.
- The rows are page configuration, not a build step: the engine never reads
  them (the page leaves them out of `recipe.rows`), and they need no host
  module of their own. They follow the role line with the `REQUIRES HOST`
  lines, before every other declaration, and are never inherited, as those are
  not. A `PACKAGE` declares none: the network is the opened image's, as its
  ENTRY is.
- The page that runs the image intersects its own policy with them: they
  narrow what the embedding admits and never widen it, for every request the
  page makes for the guest, a build in that page's `SOURCE` files included.
  The page reads them from the recipe's text, never from a snapshot or a file
  the guest wrote: from the catalog's record of the image (its `httpPolicy`,
  which the catalog's build and `dolly-build` write from the recipe), or from
  the recipe of a custom image. So does every page that runs it again: a
  restored session, a tab opened from it, which inherits them. `amy install`
  changes nothing, since a package declares none. An image without `HTTP`
  rows keeps the page's policy; `dolly-build` gives one a policy of no rule,
  so a site built with it reaches nothing.
- They are `DOLLY 8`: a recipe without them means what it meant, so no pin
  changed, and a page too old to know them refuses a recipe that has them.
  A new language version would have changed every recipe's text, and so every
  pin and image, for no change of meaning.

## Entry and startup

The browser runs the retained ENTRY once, in `/workspace` (`PWD` says so).
The site opens only an image with ENTRY and `display@0`; a host's own
terminal (`console@0`) or a native host runs the ENTRY of others. Applications enter
`/bin/foreground -i /bin/slop /etc/dolly/init.slop`, which starts the program
and then a recovery shell; toolchains that can be opened enter
`/bin/foreground -i /bin/slop`. The image ends when its ENTRY process does:
the page keeps the last frame, says how the process ended (status, signal or
failure) and offers a reload.

Sealing fails unless the image holds what ENTRY names, with the declaration
to add: ENTRY's program and the program `/bin/foreground [-i]` starts must be
retained regular files (`EXPORTS TOOL name` for a command on `PATH`), and so
must every other word naming a file or directory that exists when the recipe
finishes, link targets included. A word that names nothing then is an
argument the engine does not judge; `/tmp` starts empty.

## Packages and amy

A package is the unit of reuse: a lean image that holds only the files,
exports and environment it declares, built in a toolchain (`FROM`) or from
nothing, and installed by recipes and sessions with the same row.

Software is a package when a session would install it (`amy install cmake`)
or more than one image uses it. An application is then `core`, `posix`,
`display`, its packages and its own entry and configuration (`codex-agent`,
`neovim`); a toolchain people open is a base and `INSTALL` rows
(`rust-tools`); a toolchain remains where software is built. The same `COPY` rows in two recipes are a missing package. The core
is packaged the same way: `core` (Slop and its commands), `cc` (the C/C++
toolchain) and `dollyfile` (the recipe engine, which `amy` installs) are kept
from the toolchain that builds them; `amy`, `git` and `transfer` hold their
builds.

```text
DOLLY 8
PACKAGE ripgrep
REQUIRES HOST runtime@0
REQUIRES HOST threads@0

FROM /demos/rust/Dollyfile-rust-build <sha256>
…
EXPORTS TOOL rg
```

- A recipe installs it with `INSTALL RECIPE SHA256`, anywhere.
- A package holds its build (`FROM` a toolchain, then steps: `zlib`,
  `ripgrep`, `sdl2`) or keeps the outputs of the toolchain that built them,
  with `FROM` and `EXPORTS` (`cc`; `zig`, which also `INSTALL`s `cc`) or with `COPY`
  rows (`display`, `rust`, `cargo`), which leaves an expensive builder as it
  is.
- Packages install into standard paths (`/usr/bin`, `/usr/lib`, `/usr/share`)
  and set environment variables only for their own use: an installed value
  replaces the importer's. Installing composes no `PATH`: a command is in
  `/usr/bin`, as a launcher when its files live elsewhere (`rustc`).
- A command's manual page is one more retained file, which `man NAME` prints:
  `FILE /usr/share/man/cat1/NAME.1` for plain text (Dolly's own commands
  capture `NAME --help` there when they are built) or `man1/NAME.1` for a
  page as upstream ships it.
- The site publishes the package index at its root, `amy-index.txt`, which
  the start page links: one `NAME RECIPE SHA256 DESCRIPTION` line per package,
  the `INSTALL` row's operands and the sentence the start page shows.
  `scripts/generate-routes.mjs` writes it from the recipes and from the
  `` - `NAME`: … `` line of each README, the one description an image has
  (a recipe directive would put prose under the pin: editing a sentence would
  change the image's identity and rebuild what depends on it).
- `amy` ([`amy.c`](../programs/commands/amy.c)) takes packages from one server, an
  image directory: the one the page loads its images from (boot()'s `images`,
  the site for its own pages; a host names its own), which `packages@0` gives,
  unless `amy server URL` names another for the session in
  `/etc/dolly/packages-server` (removing the file goes back). `amy server`
  prints it. `amy` reads the server's `amy-index.txt` from `packages@0`, of
  another directory than the page's only where the page's
  [HTTP policy](http.md#policy) admits it, and keeps no copy: a published version
  serves it, as all its files, as immutable (`npm run serve` sends `no-store`),
  and `amy list`, `info` and `install` name the URL they could not read.
  `amy list` prints each name,
  whether the record holds it (the image's packages among them) and the
  description; `amy info NAME` adds the `INSTALL` row.
  A row whose recipe keeps a desktop entry (`FILE
  /usr/share/applications/NAME.desktop`) ends with a tab and the entries' names:
  the package brings an application with a window of its own, and `amy
  applications` lists those packages, installed or not.
- `amy install NAME` executes that row in a running session: the page's
  `packages@0` service ([browser boundary](browser-boundary.md#host-modules))
  hands over the verified snapshot of that pin from the server, and `dollyfile install RECIPE
  SHA256` moves the files out of it, from its end, so that the kernel never
  holds the package twice, merges the exported variables into
  `/etc/dolly/environment` and records the row as a build does; `amy
  installed` prints the record. The rows the package's record names come
  first. The engine is asked before anything is fetched for them, so a
  package the image may not hold is refused with nothing installed; it ends
  with status 3 when a row is not installed yet, and amy then fetches that
  row's snapshot and installs it the same way: `amy install cmake` installs
  `cc` and then `cmake`, and says so. No solver chooses anything: the rows
  are the pins of the recipe. The check is the recipe's: a package whose
  host modules the booted image does not declare is refused by name. Where
  the image declares `nena@0`, `amy` first has `nena` enable those the
  session lacks (it reads them from the package's receipt, the image's and
  `/etc/dolly/enabled`) and says so: `amy install tmux` in `default` enables
  `pty@0` and `sockets@0`; the page makes each switch. Looking
  a name up in the index is the only unpinned step. The service reads each
  file of a directory other than the page's only where the page's HTTP policy
  admits a GET of it, as a request of the guest's, and passes only packages
  built for the page's runtime: a pin the server does not publish, or
  publishes for another, fails by name and installs nothing.
- An `INSTALL` row the filesystem keeps, a build's or a session's, records the
  package's files in `/etc/dolly/files/NAME`, one `SIZE PATH` line per file or
  link the snapshot holds outside `/etc/dolly`, Dolly's own record of an image.
  `amy install` then says what it added (files, bytes and the commands now in
  `/bin` or `/usr/bin`), and `amy files NAME` prints the list; a package not
  installed has none.
- `amy remove NAME` takes a package a session installed away again: the
  files of its record that no other installed package records, the
  directories that leaves empty, the record and the row. A package the
  image's recipe (`/etc/dolly/Dollyfile`) installs is refused. Nothing records
  which packages need another, and exported variables stay.
- Installed files are session files, within the 8 GiB a save holds. Exported
  variables apply when the session is next loaded; the current shell keeps its
  environment ([sessions](sessions.md)).

## Building

```mermaid
flowchart TD
  recipe["Dollyfile, pinned"] --> exec
  bases["FROM / INSTALL / USE / COPY images: cached, published or built first"] --> exec
  inputs["SOURCE files the page hands over"] --> exec
  exec["/bin/dollyfile in a fresh runtime"] --> snap["Sealed snapshot: retained files, env, ENTRY"]
  snap -- "npm run image: headless Chrome on /IMAGE/rebuild/" --> packs["dist/ snapshot, packaged as shared packs"]
  snap -- "/IMAGE/rebuild/ in a browser" --> cache[("Browser image cache")]
  packs --> boot["/IMAGE/: prebuilt boot"]
```

- A root build (no `FROM`) loads the compiler seed and compiles
  `/bin/dollyfile` first ([`bootstrap.c`](../programs/bootstrap.c)); the
  recipe builds everything else, Slop included. Other builds restore their
  base image.
- Every image is cached. A cache identity is the image build ID, the recipe
  hash and the snapshot digests of the images its build reads: its `FROM`,
  `INSTALL`, `USE` and `COPY` rows and the packages those packages install. The browser uses a verified local artifact, then a published one,
  and otherwise builds the missing dependency in a disposable runtime first.
  Unpinned downloads inside a `SLOP` command are not made reproducible by the
  cache.
- Multi-stage builds: toolchains stay in images that are only built, packages
  and applications keep exact outputs, and the consumer keeps the builder's
  recipe chain in `/etc/dolly/recipes` as provenance. There is no catalog-wide
  solver.
- Images without ENTRY only build: their route shows the log.
- Published images share content-addressed compressed packs of identical file
  records, deduplicating distribution without layer mounts in WasmFS; the
  browser rebuilds and verifies each exact snapshot before restoring.
- `npm run image -- IMAGE` stages local sources, refreshes the pins of the
  site's sources and recipes and builds with the existing runtime; `--plan` only shows what
  would rebuild. External source pins are never refreshed automatically.
- Images whose dependencies are complete build concurrently, the one that starts
  the longest chain first, one headless Chrome each: one build per four cores
  and per 9 GiB of available memory; `DOLLY_IMAGE_JOBS` overrides the count.
  Each build's log is in `build/image-logs/IMAGE.log`, ending with its peak
  memory; a failed image skips only its dependents and fails the command.
- `npm run lint:dollyfiles` checks every catalog graph (references, pins,
  names, roles, host requirements, that a recipe of the chain declares
  ENTRY's programs, and that an image with ENTRY that declares `upload@0` or
  `download@0` has the `upload` and `download` commands, `transfer`'s) without
  running anything. A catalog recipe names the
  site's files by site paths: a URL of the public site is refused.

## Custom images and Studio

`/custom/` builds a pasted or uploaded recipe in a fresh sandbox; its site
paths must name files this release publishes. Dollyfile Studio adds Pi, Neovim linting and
`dollyfile-build FILE` ([Studio builds](image-build-service.md)). Custom
images can be saved as [sessions](sessions.md).
