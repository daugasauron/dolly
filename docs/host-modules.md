# Host modules

A host module is one bridge from Dolly to the browser: a directory under
[`host/`](../host/README.md) and a `module.json` that names every file of it. The page
gives the modules it has; an image declares those it needs
(`REQUIRES HOST NAME@0`).

```mermaid
flowchart LR
  subgraph M["host/display/"]
    J["module.json"]
    JS["display.mjs<br/>page + Worker side"]
    WAT["dolly-display-0.wat<br/>contract"]
    HDR["display.h<br/>C header"]
    KC["kernel.c"]
    CL["client.c"]
  end
  JS --- KC --- CL
  HDR --- CL
```

## The modules

| Module | Gives | Browser import |
| --- | --- | --- |
| [runtime](../host/runtime/module.json) | Kernel memory, clocks, time zone, entropy, local sockets, pseudo-terminals, process Workers | memory, clocks, entropy, boot text, build inputs |
| [display](../host/display/module.json) | The terminal and programs' frames | none |
| [input](../host/input/module.json) | Keys, text, paste, pointer, wheel | none |
| [touch](../host/touch/module.json) | Fingers on a touchscreen | none |
| [motion](../host/motion/module.json) | How a phone is held, as `/dev/motion` | none |
| [clipboard](../host/clipboard/module.json) | Copy and paste for programs | none |
| [aretha](../host/aretha/module.json) | Windows as files, shown by a window manager | none, nor a mailbox: its windows are kernel state |
| [http](../host/http/module.json) | HTTP(S) under the page's policy | `dolly_http_dispatch` |
| [packages](../host/packages/module.json) | The release's packages, for amy | none |
| [download](../host/download/module.json) | Offer a file to save | `dolly_download_dispatch` |
| [upload](../host/upload/module.json) | Ask for a file | none |
| [html](../host/html/module.json) | Show an HTML page or form | `dolly_html_dispatch` |
| [snapshot](../host/snapshot/module.json) | Save and restore the session | none |
| [audio](../host/audio/module.json) | Stereo PCM playback | `dolly_audio_dispatch` |
| [microphone](../host/microphone/module.json) | The microphone, after the browser's prompt | `dolly_microphone_dispatch` |
| [gpu](../host/gpu/module.json) | WebGPU | `dolly_gpu_dispatch` |
| [threads](../host/threads/module.json) | pthreads, a Worker each | none |
| [dso](../host/dso/module.json) | `dlopen` and FFI | none |
| [stack](../host/stack/module.json) | Recursion deeper than one browser stack | none |
| [console](../host/console/module.json) | A host's standard streams (Donna) | none |
| [build](../host/build/module.json) | Build an image from a Dollyfile | none: a reserved URL through `http@0` |
| [href](../host/href/module.json) | Name one of the page's links; the user's click opens it | none: a reserved URL through `http@0` |
| [nena](../host/nena/module.json) | Enable and disable modules at run time | `dolly_nena_dispatch` |

"None" means the module reaches the page through a mailbox in kernel memory,
which its provider reads; the authority is still the provider's
([boundary](browser-boundary.md)).

## How a phone is held

`motion@0` has no header and no library: its file is the interface.

```sh
$ cat /dev/motion
0 0 0 1000
-87 0 0 996
```

The page asks its user once, and a line comes each time the phone has turned, at most 60 a second, the newest one:
`x y z w` in thousandths, the turn (a unit quaternion) from the screen's axes, x right, y up, z toward who looks at it, to
axes fixed in the room, y up. Upright is `0 0 0 1000`; leaned back by ten degrees is the second line. A program takes the first
line as straight ahead. After a No the read is at the file's end; there, and where there is no such sensor or no module, an open fails.

## module.json

| Field | |
| --- | --- |
| `name`, `version` | `display`, `0` |
| `gives` | One line: what a program gets |
| `imports` | The browser imports it owns, each owned once |
| `host` | Its JavaScript provider |
| `contracts`, `headers` | Its WAT contract and C headers |
| `kernel`, `client` | Its kernel C and the client programs link |
| `phase` | When its Worker side starts: with the kernel, or once the image is restored |
| `fixed` | Why it is never switched at run time |
| `switches` | `true` for nena alone |
| `build` | Given to every image build |

Build, packaging and tests read only the manifests
([`host/manifests.mjs`](../host/manifests.mjs),
[`host/modules.mjs`](../host/modules.mjs)).

## Switching at run time

An image that declares `nena@0` may run `nena enable gpu`; the page makes the
switch. nena is the page's to give: the site gives it to `default`, an npm
embedding only when its `modules` list it ([embedding](embedding.md)).

## Rules

- `kernel/` names no module: a module's kernel side is reached only through its entry in the
  generated table (`call`, `release`, `mailbox`, `device`, `device_file` with `open_device`, `boot`,
  `open_node`). A new need is a new generic hook, never a call by name.
- A module's kernel side calls another's only through a header that module names in `files`
  (aretha's scanout through [`host/display/scanout.h`](../host/display/scanout.h)), and lists the
  module in its `dependencies`.
- A module's public header includes no other module's. Where two share a layout (aretha's record is
  input@0's), the dependent's kernel side asserts them equal at compile time.
- A module's name is its own wherever it is an identifier: directory, manifest, header, package,
  C prefix.
- A process contract (an input of every image's build ID) is added only by a core decision.
- An image holds only what its own programs use. What a module needs in every session it runs in
  arrives with the module: display@0's terminal is laid over the session at open
  ([`host/display/terminal.mjs`](../host/display/terminal.mjs)), in no image's closure, so a change to
  it rebuilds nothing.
- Check a change with `npm run build:runtime` (the same `image inputs`) and
  `npm run image -- IMAGE --plan`.

## Adding one

1. `host/NAME/` with its manifest and files.
2. Its name in [`host/manifests.mjs`](../host/manifests.mjs).
3. Its import, if any, in [`abi/dolly-browser-0.wat`](../abi/dolly-browser-0.wat)
   and a row in [the boundary](browser-boundary.md).
