# JavaScript

QuickJS-ng is the engine; Janis adds a finite Node-compatible surface over Dolly's
files, processes and HTTP. Neither is native Node. The adapters receive no
browser Worker, Fetch, socket or host-process handle.

Replacing the engine would not remove the need for Node adapters. Revisit it only
for an engine-level incompatibility, not a missing adapter; a replacement must use
Dolly's filesystem and network boundary and pass repeated-invocation and
cancellation tests.

## Images

- `quickjs`: `qjs` and the QuickJS-ng engine as a library, with `std` and `os`.
- `janis`: `janis`, QuickJS with a Node-compatible surface: `janis FILE.js`.
- `typescript`: TypeScript's `tsc`, run by Janis.
- `janis-install`: installs npm packages and a command for each program, run by Janis.
- `npm`: `node`, `npm` and `npx` over Janis: `npm install` and `npm test`.

Each package holds its own build on `system-tools`, and each is built on the
one before: `quickjs` compiles upstream's engine and `qjs` from the pinned
checkout, as upstream's `CMakeLists.txt` does; `janis` installs `quickjs` and
links Dolly's runner on its library; `typescript` installs `janis` and adds
Microsoft's npm archive. A recipe or `amy install` that names one gets the
ones below it.

A C program that is one script links the runner, `-ldolly-js -lquickjs` with
[`quickjs-runner.h`](quickjs-runner.h): `tsc`, `janis-install`, `pi` and the
games' agents are such programs. The archive is in `janis` because every
program linked with it reads Janis's scripts when it starts.

## Supported

- ESM, CommonJS and JSON modules, package `imports`/`exports` and conditions,
  `import.meta.resolve`, resolved only inside WasmFS; missing modules fail.
  As in Node, a file, `-e` or stdin runs as CommonJS unless `.mjs`, package
  `type` or import syntax makes it ESM. Built-in modules and ESM views of
  CommonJS are generated in memory. `require()` finds a package by its `main`
  and gives an ES module's namespace, as Node 22's; `Module._extensions`,
  `_load` and `_resolveFilename` may be wrapped, as ts-node and test runners do.
  An import that names something Node's module has and Janis's lacks links, and is `undefined`.
- `console` and `util.inspect` show values as Node does, in colour on a
  terminal. `node:vm` contexts are realms of their own: a script's globals and
  its object's properties are brought together before and after it runs.
- `Intl`: CLDR en-US date, number (standard, compact, percent) and relative
  time formatting in the clock's zone, plus `Segmenter` and `Locale`;
  QuickJS has no ICU, so other locales resolve to en-US and unsupported
  options throw `RangeError`.
- `process.exit` cannot be caught. Uncaught errors and unhandled rejections
  reach `process` listeners or fail the process. Errno errors carry Node's messages, stacks start with the
  message, and runtime frames read `node:internal/janis`.
- Descriptor-based `fs` with positioned I/O and promise wrappers; open files
  survive rename and unlink. Dolly has no change notification, so `fs.watch`
  polls metadata every second and `fs.watchFile` at its interval.
- Buffers, encodings, paths, URLs, events, timers, crypto helpers, tty streams
  and stateful UTF-8 decoders ([`dolly-node.js`](dolly-node.js)).
- `child_process` with pipe-backed stdio, exit codes versus signals, kill and
  timeouts. As in Node, SIGPIPE is ignored (children start with the default):
  a write to a pipe nobody reads fails with `EPIPE`, which the stream reports
  as `error` and `console` drops. `fetch()` over the HTTP broker with
  streaming bodies and abort; WHATWG streams with `pipeTo`, `pipeThrough` and
  transformers. One cooperative event pump serves promises, timers, HTTP and
  child pipes.
- `WebAssembly`: modules run in WAMR's fast interpreter inside the process
  ([`quickjs-wasm.c`](quickjs-wasm.c)), so a Node program whose parser or
  codec is a module runs: Rollup's, for one. `Module`, `Instance`,
  `validate`, `compile` and `instantiate`; functions cross both ways with
  `i32`, `i64` as BigInt, `f32` and `f64`; an instance's memory is an
  `ArrayBuffer` over the interpreter's, detached when it grows. Modules may
  use bulk memory, multi-value, sign extension, saturating conversions, tail
  calls and tables of functions.

## janis-install

`janis-install [--prefix DIR] [--integrity SRI] NAME[@VERSION]...` does with
the npm registry what `npm install --global --ignore-scripts` does
([`janis-install.mjs`](janis-install.mjs)):

- It reads the registry's abbreviated metadata through the HTTP broker,
  chooses versions as npm does (a tag; for a range, the `latest` tag when it
  satisfies it, else the highest version that does) and places the tree in
  one `node_modules` directory (`/usr/lib/node_modules`), nesting a version
  beside the package that needs it when another is at the top.
- Each tarball is checked against the metadata's `integrity` with sbase's
  `sha512sum`, decompressed with `gzip` and unpacked as npm unpacks it.
  `--integrity` pins one `NAME@VERSION`, which is then fetched from the
  registry's tarball path without metadata, as a recipe does.
- Each command a named package declares becomes `/usr/bin/COMMAND`, a Slop
  launcher that runs `janis FILE "$@"`; a command another package installed
  is not replaced.
- An optional package for another `os` or `cpu` (Janis's are `wasm` and
  `wasm64`) is skipped and a required one refused. Lifecycle scripts are
  named and not run. A package with `binding.gyp`, a native addon to compile,
  is refused, or skipped when optional. Git, file, URL and workspace
  specs are refused, and an alias as a named package.
- Beside a `package.json` and without a name it installs what the project asks
  for into `./node_modules`, as `npm ci --ignore-scripts` does from
  `package-lock.json` when there is one, and writes `node_modules/.bin`:
  `node_modules/.bin/tsc`. It writes no lock file and links no workspaces.
- A company's registry is npm's own setting: `registry`, `@SCOPE:registry` and
  `//HOST/PATH/:_authToken` (or `:_auth`, or `:username` with `:_password`) in
  `./.npmrc`, `~/.npmrc` or `/etc/npmrc`, `${NAME}` read from the environment;
  `npm_config_registry` or `--registry URL` for the registry alone. Tarballs the
  metadata places at `registry.npmjs.org` are read from that registry
  (`replace-registry-host=always`: all of them). A token goes to no other host
  or path. An embedding with an HTTP policy needs a row for the registry:
  `HTTP GET https://npm.example.com/api/npm/all/* authorization`.

## npm

`amy install npm` gives a cloned repository the commands its scripts call.
[`npm.mjs`](npm.mjs) is Dolly's own, not npm Inc.'s: `npm install`, `ci`, `run`,
`test`, `start`, `exec`, `ls` and `init`, and `npx`; the rest is refused by name.
Scripts run in Slop with `node_modules/.bin` on the `PATH`, npm's variables, and
their `pre` and `post` scripts. `node` is `janis`, whose version says so
(`v22.19.0-janis`). `package-lock.json` is read and never written.

What runs under it, tried on Janis's own code with the packages of December 2026:
`node --test`, Mocha 11, Jest 29 with Babel, Jasmine, tape, Sinon, Chai, `nyc`,
`tsc` 5 and 6, ESLint, Prettier, Rollup as `@rollup/wasm-node`.

What cannot: Jest 30, Vitest, Vite, esbuild, `tsx`, SWC and Rolldown are native
programs for other systems; AVA needs worker threads; tests that start a server
and connect to it (supertest, Playwright) need a socket.

`node:test` ([`janis-test.js`](janis-test.js)) has tests, suites, subtests, hooks,
mocks and mocked timers, one test at a time, with the `spec` report. Without:
snapshots, coverage, `mock.module`, `run()` and `--watch`.

## Key files

- [`quickjs-main.c`](quickjs-main.c), [`quickjs-wasm.c`](quickjs-wasm.c), [`janis.c`](janis.c),
  [`janis.js`](janis.js), [`dolly-node.js`](dolly-node.js): the runtime.
- [`Dollyfile-quickjs`](Dollyfile-quickjs), [`Dollyfile-janis`](Dollyfile-janis),
  [`Dollyfile-typescript`](Dollyfile-typescript), [`tsc-dolly.mjs`](tsc-dolly.mjs),
  [`Dollyfile-janis-install`](Dollyfile-janis-install), [`Dollyfile-npm`](Dollyfile-npm): builds. Upstream's `quickjs-libc.c` (`std`, `os`) is in `qjs` and not in Janis.
- Tests: [`test/`](test/).

## Limits

- `qjs` is upstream's command and has none of what follows `janis` here: its
  modules are upstream's `std`, `os` and `bjson` (`--std`), `os.Worker`
  among them, and `os.exec` fails (nothing forks).
- No native addons and no worker threads
  (constructing a `Worker` fails
  with `ENOSYS`). Requiring an ES module that awaits at its top level fails with
  `ERR_REQUIRE_ASYNC_MODULE`.
- WebAssembly is interpreted (Rollup's parser takes four times its time in
  Node), and a module or instance is never freed. `Memory`, `Table` and
  `Global` are those an instance exports: constructing or importing one
  fails, as do `externref`, `funcref` and `v128` values across a call, and
  modules that need SIMD, exceptions, threads, GC or memory64 fail to
  compile. Ctrl-C does not interrupt a loop inside a module.
- Only three stdio descriptors; IPC fails. A `detached` child outlives Janis;
  any other is killed when Janis has nothing more to do, and not by `process.exit`.
- `os.cpus()` is empty; `os.totalmem`/`freemem` and `process.memoryUsage` fail with
  `ENOSYS`. `chmod` reaches the kernel, which checks the path and changes nothing.
- `redirect: "manual"` is rejected; response chunks are buffered eagerly.
- Readable streams other than stdin are push-only. `fs.rmdir`'s deprecated `recursive`,
  `createWriteStream`'s `start`, `COPYFILE_FICLONE_FORCE` and `structuredClone`'s
  `transfer` fail explicitly.

Test: `npm run test:demos -- javascript` ([`test/`](test/)).
[`node-oracle.mjs`](test/fixtures/node-oracle.mjs) runs the same API cases in Node
and in Janis and requires identical results.
