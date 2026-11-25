# Host modules

A host module is one bridge between the Wasm userspace and the browser, in one
directory. Each `NAME/module.json` names every file of its module, which are
the files of its directory but itself and its generated `abi.mjs`; only a
runtime's names files elsewhere ([Runtimes](#runtimes)). A page has
the modules its embedding names, by the URLs of their manifests: the registry
([`modules.mjs`](modules.mjs), `hostRegistry`) loads those and no other, on the
page and in the Worker. [`manifests.mjs`](manifests.mjs) lists the modules this
repository builds; the build, packaging and ABI tests read those manifests, and
a page of the site names those its route uses ([`site.mjs`](../site/site.mjs)).

```json
{ "name": "http", "version": 0, "dependencies": ["runtime@0"], "phase": "kernel",
  "imports": ["env.dolly_http_dispatch"], "host": "http.mjs",
  "contracts": ["dolly-http-0.wat"], "process": [], "headers": ["http.h", "http-abi.h"],
  "kernel": ["kernel.c"], "client": ["client.c"] }
```

| Field | Meaning |
| --- | --- |
| `name`, `version` | The requirement `name@version` that images (`REQUIRES HOST`) and executables (`dolly.host` records) name |
| `gives` | One line of what the module gives a session, as `nena` lists it |
| `fixed` | Why the module is never enabled or disabled after boot (below); absent when `nena@0` may switch it |
| `provides` | `"kernel"` on a runtime (below); absent otherwise |
| `switches` | `true` on the one module whose page side is given the registry's `list`, `enable` and `disable` (`nena`); absent otherwise |
| `build` | `true` on a module every build enables beside its recipe's (the network for its steps, threads, libraries and stacks); absent otherwise |
| `dependencies` | Modules this one uses through `get(name)` |
| `phase` | When the Worker side's `start` runs: after the kernel loads (`kernel`) or after the image is restored (`image`); absent on a module whose Worker side needs no `start` |
| `imports` | Kernel Wasm imports this module provides; `abi/dolly-browser-0.wat` is their reviewed allowlist |
| `host` | Trusted JavaScript: `check()`, `browser()` and `worker()` sides ([`modules.mjs`](modules.mjs)); a module with a client exports the `digest` it implements |
| `processWorker` | Trusted JavaScript served inside the process Worker, bundled as `dist/dolly-process-NAME.mjs`; `dso` and `stack` have one (below) |
| `contracts` | WAT of the kernel boundary: its exports are kernel exports, its imports the host's |
| `process` | WAT of process-side ABIs, such as the threads entry point |
| `headers` | C API and packets, installed as `<dolly/NAME.h>`; `NAME-abi.h` is generated from the WAT constants and carries the module's ABI digest |
| `kernel` | Kernel C; defines `dolly_NAME_kernel`, the process operations it handles and its release hook ([`process-kernel.h`](../kernel/process-kernel.h)) |
| `client` | Process C linked as `libdolly-NAME.a`; it records `DOLLY_HOST_REQUIRE(NAME, VERSION, DOLLY_NAME_ABI_DIGEST)` |
| `tools` | Process C a package builds from the module's directory: a program (`stack-wrap`) or a library over the module (http's `libcurl.c`, which the `curl` package builds); optional |
| `seed` | A script the build runs in the toolchain container that writes `build/process-sysroot-parts/NAME/`, the module's part of the process sysroot, which the seed holds as `NAME/`: threads@0's is the threaded libc `cc -pthread` links, with the module's client; optional |
| `package` | The package whose recipe installs the module's headers and clients, which the seed then leaves out; absent when the seed holds them |
| `fixtures` | A Node script the build runs, given the toolchain container's command, once the contracts are assembled: it builds the module's contract fixtures into `build/` for its tests and checks them (dso@0's hosts and libraries); optional |
| `requested` | `true` on a module whose client defines names of libc's (`sockets`, `pty`): `cc` links it only when a program asks (`-ldolly-NAME`), so its package installs it in `/usr/lib`, not among the clients `cc` links unasked (`/usr/lib/dolly/process`); absent otherwise |
| `ccExports` | What `cc` exports from a program built with an option: `{"rdynamic": [...]}` (dso@0's allocator, which selects its client), `{"pthread": [...]}` (threads@0's entry); the process sysroot holds each list as `OPTION.exports`; optional |
| `ccSysroot` | The option whose links take the module's `seed` part in place of the sysroot's own libraries (`"pthread"`: threads@0's threaded libc); the process sysroot names the part in `OPTION.sysroot`; optional |
| `files` | The module's other files: the JavaScript its `host` and `processWorker` import, the headers its C includes that programs do not (input's `ring.h`) and the sources its `seed` builds (threads@0's client and libc pthreads); optional |

The core (the kernel, the supervisor, the Workers, `boot()` and the registry)
names no module but `runtime@0`. A module attaches to it only at these points,
each a field of its manifest or a member of its provider:

- **Kernel side** (`kernel`): its entry in the kernel's module table
  (`dolly_NAME_kernel`, [`process-kernel.h`](../kernel/process-kernel.h)): the
  process operations it answers and its release hook; `mailbox`, for a module
  that runs a process on several Workers (`threads`); `device`, for a device
  leased per process (`gpu`, `audio`, `microphone`, `nena`); `terminal_output`
  and `terminal_input`, the halves of the terminal the boot starts on
  (`display`, `input`). It raises signals for delivery with `dolly_kernel_raise`
  (`pty`) and opens streams with `dolly_kernel_socket_open` (`sockets`, `pty`,
  `console`).
- **Browser authority** (`imports`): the kernel imports it provides, each a row
  of `abi/dolly-browser-0.wat` and [the review map](../docs/browser-boundary.md).
- **Its own kernel exports** (`contracts`): what its provider calls.
- **Its provider** (`host`): the registry's hooks below, and two roles the
  runtime offers: the thread provider (`threads`: which programs are threaded,
  the export a thread starts at, their Workers and the kernel's bookkeeping)
  and code served inside process Workers (`processWorker`: `dso`, `stack`). A
  module that starts programs on streams of its own passes `start` to the
  supervisor's `spawn` (`console`).
- **Programs** (`process`, `headers`, `client`, `tools`): the ABI executables
  compile against and record, and the C built over it; `seed`, its part of
  the process sysroot (threads@0's threaded libc, `host/threads/pthreads.c`).

A provider's `browser()` receives the page's shared resources (`mount`,
`canvas`, `keyboard`, `applicationBase` (the image directory), `site` (the
root of the site's routes, when the embedding has one), `imageBuilder` (on
the site's routes, what build@0 builds with: it resolves to `inspect(source)`,
a Dollyfile's parse, `build(source, network, report, signal)` (`network`: the page network's `builder()`), which
builds its custom image and resolves to the image's descriptor in the image
cache, and `open(record)`, which opens a completed one in a tab), `network` (the
page's HTTP policy, which judges and counts what leaves the page for the guest:
`admit(url)` for a GET a module makes for it, `fetch(url, limit)` for a
build's `SOURCE` file, `refused`, `inherited()` and `builder()`,
[`network.mjs`](../page/network.mjs)), `showStatus`, `fatal`
and `indicators` (`hold(holder, held)`, `show()` and `corner(name)`, the
column of a corner an indicator goes in, which gives it the indicators' look,
[`page-indicators.mjs`](../page/page-indicators.mjs))), and `claimsKey(event)` and `surfaceSize()`, what the other
modules' `claimsKey` and `surfaceSize` (below) say; its `worker()` receives
`runtimeBase` (where the runtime's files are served) and `abi` (the modules
executables may record now, with their digests). Both receive `send` to the
other side, `ask` (a message whose handler's result, or error, comes back),
`get(dependency)` and their `configuration`; `check()` receives the page's
resources too, and on a switch after boot the `signal` that is aborted once
the registry stops waiting.
The page side holds no view of kernel memory ([browser boundary](../docs/browser-boundary.md)):
the Worker side owns the module's mailboxes and sends the page copies, and the
page side keeps its DOM work and sends what the user does.
`get("runtime")` on the Worker side gives the kernel's `memory`,
`serviceDeferred()`, which resumes the programs waiting on a device,
`serviceOnNotify(words, index)`, which does so each time a mailbox word is
notified, `leaseBridge(lease, mailbox, send)` for a device
leased per process ([`runtime/lease-bridge.mjs`](runtime/lease-bridge.mjs)) and
`kernelPlugin(bytes, kernel)` for a resident library linked into the
kernel. A device module imports only its own files, so it can be delivered on
its own (the npm packager refuses one that imports more): its generated
`abi.mjs` carries its contracts' constants and the
process contract's errno numbers, as its C includes `<dolly/process.h>`. It is
admitted also where the browser has no such device (no WebGPU adapter, no
Web Audio): it grants nothing then, OPEN fails with `ENODEV`, and a program
goes on without it. The
modules that are the runtime's own machinery (`runtime`, `http`, `threads`,
`dso`, `stack`, `nena`, `snapshot`, `packages`, `build`) also import the
runtime's files: `page/`, `host/*.mjs` and a runtime's directory. What the page
and its Workers load of a module (its `host`, its `processWorker` and what they
import) reaches nothing else outside its directory, no other module's files and
none of the site's: the site gives a module what it uses as resources (`site`,
`imageBuilder`) ([`host-modules.test.mjs`](../test/host-modules.test.mjs)).
A provider returns an instance whose optional members the registry
calls: `start` (Worker/page handshake), `messages`, `bindings` (kernel
imports), `service` (periodic work), `imageRestored(context)` (after the system
image is restored, before image-phase starts), `claimsKey(event)` (take a key
from the guest's input), `surfaceSize`, `entryStarted(context)` (the image ENTRY may
now run), `ended()` (the links, `{ text, href }`, it offers on the page's
notice once the image has ended), `dispose` and `disabled` (below); and whose optional records
the registry assembles:
`configuration` (what the page side gives its Worker side's `configuration`,
with `transfers`, the objects it transfers, such as the display's canvas),
and `page` (members of `window.__dolly`, by descriptor). A module may
also export `boot(route)`: at most one selects what a route boots, returning the
image, a bootstrap label, the custom image record it restores and its own
configuration, as the snapshot module does for `/session/`.

A module's operations and packets are its own: op numbers are globals in its WAT
contract, packets are in its header; a device leased per process frames each
in a `dolly_device_header` (`<dolly/runtime.h>`). `DOLLY_NAME_ABI_DIGEST` is
the SHA-256 of what an executable compiles against: its process WAT, its other
headers and the constants its contracts give `NAME-abi.h`, so any edit to them
changes the identity its client stamps. The loader refuses an executable whose
digest differs from the provider's, as it refuses a wrong `dolly.process` stamp
([`requirements.mjs`](requirements.mjs)).

Adding a module takes its directory, one name in `manifests.mjs`, its imports
in `abi/dolly-browser-0.wat` and its row in
[browser boundary](../docs/browser-boundary.md); the last two are where a human
reviews the authority it adds. Its header and client reach programs through a
package, `Dollyfile-libdolly-NAME` named as the manifest's `package`, which
`scripts/build.sh` then leaves out of the seed, and a recipe that compiles
against them installs (a package `USE`s) it, as `ghostty-build` does display's
and input's (stack's is `stack-wrap`, html's `html`, which holds its command
too). The seed holds the headers and clients of the two modules without one:
http@0's, which libcurl (`http/libcurl.c`, the `curl` package) and the programs
linking it compile against without installing a package, and dso@0's, whose loader the seed compiler exports for `cc -rdynamic`; threads@0's
client is in its part, the threaded libc `cc -pthread` links. A module without imports may instead own a
reserved origin of the HTTP broker ([`http/local-services.mjs`](http/local-services.mjs)),
as `build` does: its service admits each request itself.

## Modules switched at run time

`nena@0` lets the session of an image that declares it enable and disable
modules ([process model](../docs/process-model.md#host-modules-at-run-time)).
Its page side alone is given the registry's `list`, `enable` and `disable`
([`modules.mjs`](modules.mjs)); the page attaches or detaches its side and the
Worker's follows by message, starting the provider with the context of boot.
A module that can be switched therefore keeps to this: `browser()` and
`worker()` may run again after `dispose()`, which lets go of what the side
holds of the page (DOM, listeners, Workers); `disabled()` follows it when the
module is switched off and the runtime goes on, and takes back what the
module gave the runtime or a dependency (a registered service, the thread
provider). An import asks at each call whether its module is enabled. A
module that cannot keep to this (it consumes page state once, or what it
starts cannot start twice) says why in `fixed`. A module that an enabled one
depends on is not disabled (http@0 while build@0 is on the page).

## Modules served in the process Worker

`dso@0` (the loader behind `dlopen` and the FFI dispatcher) needs one
process's instance and function table, not the kernel, so its operations are
answered in that process's own Worker. Its Worker side fetches the bundle
once at boot and registers it with the runtime (`serveInProcess`); the
supervisor puts it in the start message of exactly the executables that
record the module, and their Worker imports it before `_start`
([`process-worker.mjs`](../page/process-worker.mjs)). Every other Worker loads
none of it, in an image that declares the module too, so declaring it costs a
program that does not record it nothing. An executable records `dso@0` when it
links a member of `libdolly-dso.a`: `cc -rdynamic` selects the loader's client,
a call to `dolly_ffi_*` the FFI client. A program that only calls `dlopen`
gets the process libc's refusal and records nothing. In a program using
`threads@0` it serves every thread's Worker, each with a function table of its
own: a call works in any thread, and in a host what one thread's loader or
closure adds, every thread adds at the same index
([process model](../docs/process-model.md#threads-dsos-and-ffi)).

`stack@0` lets a program recurse deeper than one browser stack
([browser stack](../docs/browser-stack.md)). An executable records it once
`stack-wrap` has rewritten it (`Dollyfile-stack-wrap`, which holds the header
the seed leaves out): each function that makes calls charges its frame against
the program's `dolly_stack_room`, and one that finds too little room calls
itself again through `DOLLY_STACK_CONTINUE`. The provider answers in the
process's Worker by running the program's `dolly_stack_continue` on a fresh
stack, and sets each stack's room. It serves every thread's Worker of a
program using `threads@0`.

## Local sockets

`sockets@0` has no import, no page or Worker side and no browser authority.
Its kernel side is a descriptor kind of the runtime's table
([`process-kernel.h`](../kernel/process-kernel.h)). Its client defines the
libc's socket calls, which many programs reference for a network path they
never take here, so `cc` does not link it with the other clients: a program
asks with `-ldolly-sockets`
([process model](../docs/process-model.md#local-sockets)). That argument
comes before the archives `cc` adds, and the linker takes each name from the
first archive that defines it; every other program gets libc's refusals
([`socket-refusals.c`](../process/socket-refusals.c), an object that
names the same functions and nothing else) and records nothing.

## Pseudo-terminals

`pty@0` has no import and no page side either: its kernel side opens a
pseudo-terminal for a program, a descriptor kind of the kernel's own
([`kernel/pty.c`](../kernel/pty.c)), which the boot terminal is too, and the
supervisor delivers the signals one raises for the programs on its slave
([process model](../docs/process-model.md#pseudo-terminals)). Its client
defines the libc's `openpty`, so a program asks with `-ldolly-pty` as one
asks for sockets (the `libdolly-pty` package). The libc itself forwards `ioctl(TIOCSWINSZ)` on a master. `console@0` is a
root process's standard streams that the host holds, a pseudo-terminal's
master or three pipes: no program calls it, and its terminals are the
kernel's, through `kernel/pty-kernel.h`.

## Runtimes

A runtime is a module whose manifest says `"provides": "kernel"`; `runtime@0`
is the one this checkout ships, and nothing else about it is special. Every
image declares exactly one with the line of any module (`REQUIRES HOST
runtime@0`). The lint, the page and a build host find it through that field,
never through its name, and a module that others merely depend on is not
thereby declared. A runtime provides:

- the process ABI (`process`: [`dolly-process-0.wat`](../abi/dolly-process-0.wat),
  the gate contract, `process.h`) that its executables compile against;
- the supervisor and image contracts (`contracts`:
  [`dolly-supervisor-0.wat`](../abi/dolly-supervisor-0.wat),
  [`dolly-image-0.wat`](../abi/dolly-image-0.wat)): spawn, wait, signals, the
  terminal mailbox, and the snapshot format of every image and package built
  on it;
- the time zone ([`dolly-timezone-0.wat`](../abi/dolly-timezone-0.wat)), as it
  gives the clocks: its Worker side asks the browser its zone's name once and
  hands it to the kernel before the image is restored, which makes it `TZ` of
  the environment every process starts from. An image's own environment
  replaces it, the rules are the image's (`tzdata`), and programs read `TZ`
  as anywhere;
- the kernel (`kernel`: its sources link as the kernel itself, not as a
  `dolly_NAME_kernel` module) and its outer `imports`, bound through
  `bindings` like any module's;
- a Worker instance with `memory` and `supervisor(dolly)`, which the registry
  hands out as `host.kernel`;
- the seed (`dist/dolly.data`, a snapshot in the image format: the compiler,
  libc adapter and bootstrap commands built for its process ABI), which a
  build restores when a recipe has no `FROM`.

Its manifest names these files where the checkout keeps them (`abi/`,
`include/dolly/`, `kernel/`, `process/`), and its directory holds its provider.

Images and packages record their runtime as they record any module: the line
goes into the artifact and its receipt. The page refuses an image whose
runtime it does not provide before ENTRY, naming it; a build refuses a recipe
without one, naming the line to add; `INSTALL` and `amy` refuse a package
whose runtime the installing image does not declare.

Executables carry no `dolly.host` record for their runtime. What an executable
speaks to a runtime is the process contract, and its `dolly.process` stamp is
the identity of exactly that: the typed interface and the bytes of
`process.h`, checked on every executable before instantiation, with or without
a libc ([machine contracts](../abi/README.md)). An executable built for a
runtime with another process contract is refused by that check; runtimes that
implement the same contract run the same executables.

[`worker-image.mjs`](../page/worker-image.mjs) and the process loader still
load this runtime's kernel, seed and process contract by fixed path; a second
runtime needs its provider to name them.
