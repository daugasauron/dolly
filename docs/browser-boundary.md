# Browser boundary

Assume every program, file and byte of the userspace is compromised. It can
then do only what the trusted providers below allow. This is the review map:
change it with any import, mailbox or module.

Trusted: the browser, the page's and Workers' JavaScript, the host modules.
Outside the model: engine bugs, XSS, a host that rewrites the HTML, and a
build, which runs a recipe its user chose (`dolly-build`'s steps reach what
the building machine reaches).

What crosses: the imports of `abi/dolly-browser-0.wat`, the kernel exports the
Workers call and the mailboxes they read (each module's WAT; both exact in
[`test/dolly.artifacts.mjs`](../test/dolly.artifacts.mjs)), and the messages
the Workers post to the page. Every value in them is the attacker's.

```mermaid
flowchart TB
  G["Kernel + processes<br/>assume compromised"]
  G --> IMP["imports: runtime, http, download,<br/>html, gpu, audio, microphone, nena"]
  G --> MB["mailboxes: display, input, touch, motion,<br/>clipboard, upload, snapshot, packages"]
  G --> PW["in the process's own Worker: dso, stack"]
  IMP --> POL["the page's HTTP policy"] --> F(("fetch"))
  MB -- "packages: another directory, with http@0" --> POL
  MB --> U["a user's click, key or paste"]
  POL -- "href: a name of the page's list" --> U
  IMP --> PR["the browser's own prompt (microphone)"]
```

The page holds no view of kernel memory: only Workers do, and the page gets
copies ([`test/boundary-browser.mjs`](../test/boundary-browser.mjs)).

## Pages in windows

The site's front page opens images in windows ([`site/windows.mjs`](../site/windows.mjs),
[test](../test/windows-browser.mjs)), each a frame of that image's own page.

- The front page and the frames are of one origin, so a frame has what the image's page has in a
  tab of its own, and no `allow` or `sandbox` attribute changes that.
- `frame-ancestors 'self'` in the site's policy
  ([`scripts/serve.mjs`](../scripts/serve.mjs)) keeps every other origin from framing a page of the site.
- An address's fragment that matches `#[a-z0-9-]{1,48}` reaches the userspace as the file
  `/tmp/opened-with` ([`site/route.mjs`](../site/route.mjs)): whoever makes a link chooses it, so a
  program matches it against a list of its own.
- The front page asks only whether `navigator.gpu` is there, to say that a demo needs it; it requests
  no adapter. It reads whether the visitor asked the browser to save data (`navigator.connection.saveData`)
  and then fetches no picture ahead; the answer is neither sent nor kept. Ctrl+Shift+X in a frame is the window's: it leads the keys to its bar.
- The page of a demo that needs WebGPU requests one adapter before it fetches anything of the demo
  ([`site/needs-webgpu.mjs`](../site/needs-webgpu.mjs)), reads only whether it came and gives it to nobody.

## What each module may do

[`abi/dolly-browser-0.wat`](../abi/dolly-browser-0.wat) is the exact import
allowlist; [`test/browser-apis.test.mjs`](../test/browser-apis.test.mjs) is the
exact list of browser APIs each module calls. A change to either is a change
to this table.

| Module | Channel | Authority |
| --- | --- | --- |
| `runtime@0` | memory, clocks, entropy, boot text, build inputs | Grow kernel memory to its maximum, which the page chose (`memory`); the clocks; the browser's time-zone name (`TZ`, 64 bytes); its processor count (`navigator.hardwareConcurrency`), one whole number from 1 to 18, read once by the trusted Worker, which any program sees (`nproc`) and one that may use the network can pass on; 64 KiB of entropy a call; process Workers, made by the page from `blob:` URLs only, each memory's ceiling the program's declared maximum capped by the kernel's limit for it (a kernel's larger answer changes nothing). Local sockets and pseudo-terminals stay in kernel memory, between processes only (512 sockets, 32 pseudo-terminals), and grant nothing of the browser: no network |
| `http@0` | `dolly_http_dispatch`, 16 slots | The one network edge, under the page's policy ([network](http.md)) |
| `download@0` | `dolly_download_dispatch` | One file at a time into a Blob; saved only on the user's click; 4 waiting |
| `html@0` | `dolly_html_dispatch` | One document of 1 MiB in a sandboxed, scriptless popup the page rebuilds from an allowlist of elements. A document that is one PNG, 4096 pixels a side by its header, gives its bytes to the browser's decoder (`createImageBitmap`) and is drawn on a canvas of the page's: the embedding's page is offered it first, as the event `dolly-picture` with the canvas and the alternative text, and the user's click on Save keeps those bytes as `picture-N.png`, the page's name, through a blob URL the page makes. No address of the document is among them; after the user closes one, none for 2 s; returns the submitted form's fields, 64 KiB |
| `upload@0` | mailbox | A file the user picks, or drops on the page, and its name, no path; each offer of a dropped file to one request at most, and again under a numbered name where its name is taken. For a dropped file no program asked for, the page's Worker starts the image's own `/bin/upload /workspace/` as a root process without standard streams; no name is in the command |
| `snapshot@0` | mailbox | Save and restore the filesystem (16 GiB) on the user's action |
| `display@0` | mailbox | Publish checked RGBA frames and a cursor; read the surface size and colours; the selection reaches the clipboard on the user's Ctrl+Shift+C. The page compiles the terminal from the `display` package of its own image directory, checked as an image is; no byte of Wasm memory names or holds it |
| `input@0` | mailbox | Receive bounded records of keys, text, paste, pointer, wheel, focus; pointer lock only after a press on the canvas; the browser's Back as the key BrowserBack, through one history entry a press adds while a program holds the lease, not in a frame, whose history is the embedding page's |
| `touch@0` | mailbox | Fingers on the canvas, 10 at once, while a program holds the lease; up to 12 labelled buttons |
| `motion@0` | mailbox | How the device is held: a turn in thousandths, at most 60 a second, while a program has `/dev/motion` open and the page is seen, and only after the user's Allow in the page's own row under the canvas ([`page/question.mjs`](../page/question.mjs), its keys never the program's), asked once a page when a program first opens the file (then Safari's prompt too; Chrome and Firefox on Android have none). No listener before; a No stands for that page, also when `nena@0` switches the module off and on, and a sensor that gives nothing within three seconds of an Allow is a No. A compromised userspace can hold the file open, so an Allow lasts as long as the page. No acceleration, rate or compass heading |
| `clipboard@0` | mailbox | Write 256 KiB of text to the clipboard, only while the page has the focus and the user's activation; read nothing |
| `aretha@0` | none | Nothing of the page's: windows as files in kernel memory, no import, no page code, no mailbox; a manager shows them through `display@0` and `gpu@0` |
| `gpu@0` | `dolly_gpu_dispatch` | Bounded WebGPU packets: 56 scopes (one for each process), one canvas, a frame of at most 4096 × 2304 pixels in any shape, bytes counted and bounded by the device; at most 128 MiB of all scopes' writes together waiting to run in the browser; each scope's requests run one after another and the scopes' beside each other, so up to 56 batches wait at once, each scope with at most 64 submissions and three frames queued, all together with 512 submissions; a batch's validation errors reach its own scope alone; no frame presented while the page does not display the canvas (Intersection and Resize observers, `checkVisibility`); nothing without an adapter. IMPORT: a scope holds a buffer of another live scope of this page's device by its handle (scope << 32 \| buffer), buffers only, at most 64 a scope (else EBADF, EINVAL, ENOSPC); a shared buffer's bytes stay counted until its last holder releases it or ends |
| `audio@0` | `dolly_audio_dispatch` | Stereo PCM out, 4 streams of 1 s, no capture. Each of the 4 has one ring of a fixed size, made with the page and outside the kernel's memory, which only the Worker's trusted side writes (samples checked finite, clamped to 1, frames counted against the 1 s) and the audio thread reads, every position masked to the ring; a slot's ring and its one node serve its streams one after another, so opening and closing make no new ones |
| `microphone@0` | `dolly_microphone_dispatch` | Mono PCM of the default input, only through the browser's prompt; no device list |
| `nena@0` | `dolly_nena_dispatch` | Ask the page to switch a module of its fixed registry; a switch grants what that module's row says |
| `threads@0` | supervisor | A Worker per thread, 384 in the page |
| `dso@0`, `stack@0` | the process's own Worker | Instantiate the process's own Wasm in its own memory; call on a fresh stack. Nothing outside that process |
| `console@0` | kernel exports | Standard streams of a root process the page starts; the page holds about 4 MiB of each stream its reader has not taken |
| `build@0` | reserved URL via `http@0` | Start a disposable image build |
| `href@0` | reserved URL via `http@0` | Name one of the links the embedding listed (`links`, at most 128, names of `[a-z0-9-]`, 32 bytes) and read their names and texts; the page then shows its own text and URL for that link, one note at a time, and only the user's click on that note opens it, in a new tab with `noopener noreferrer`. A link the embedding gave an `open` function is opened by that function at once, but only within the moment after the user's own press or key (`navigator.userActivation`): so a program can choose which of the page's own links that press opens, as the site's front page does ([`site/front.mjs`](../site/front.mjs)). Where the embedding allows it (`openLinks: true`; the site does), also give an address, at most 2,048 bytes: http or https, no name or password, not this computer's own names nor the page's origin. The note shows its host and the whole of it as the browser reads it, answers only to a press half a second after the last one (`answersOnlyWhenStill`). What a program writes into such an address leaves with the user's click. Else no byte of the guest reaches the URL or the note |
| `packages@0` | mailbox | An image directory's index and verified package snapshots; another directory only while `http@0` is enabled, each file admitted and counted by the HTTP policy |

## Rules

- `REQUIRES HOST` and an executable's `dolly.host` records demand; they grant
  nothing. A module the page does not give does not exist, on the page or in
  the Worker.
- Only `nena@0` changes a session's modules after boot, and only where the
  image declares it **and** the page gives it. The site gives it to `default`;
  an npm embedding only when its `modules` name it. `runtime`, `build`,
  `display`, `input` and `snapshot` never switch. A switch changes no policy
  and skips no browser prompt.
- The HTTP policy is the page's and survives total compromise. **Without one,
  any HTTP(S) URL is admitted: that does not prevent exfiltration.** An image's
  `HTTP` rows narrow it, never widen it; a tab opened from the page inherits it.
- Denied requests never reach `fetch`; credentials are removed unless a rule
  names them; explicit rules refuse redirects; `*.dolly.invalid` never reaches
  `fetch`.
- A request the guest shapes exists only while `http@0` is enabled. Three
  callers ask the policy: the broker, `packages@0` for another directory, a
  build's `SOURCE` rows (a guest names those only through `build@0`).
- Fixed loaders only: no guest-chosen URL, path or JavaScript is ever loaded.
  Guest text reaches the page as text, pixels or `html@0`'s allowlisted
  elements, and guest bytes the browser's image decoder as `html@0`'s PNGs alone; [`test/browser-apis.test.mjs`](../test/browser-apis.test.mjs)
  counts the sinks that parse markup or load code.
- A build runs in a Worker of its own with the build's modules; the image it
  built runs with the modules its recipe declares.
- Each image a build starts from is the one the directory publishes, checked by
  its digest, wherever the site's image cache keeps it; one the directory does
  not publish is built for that build alone. An image a build made runs only in
  the tab that built it or one the user opens it in.
- A root build writes the files of `dist/dolly-seed-runtime.data` over the seed
  only at `/bin/dollyfile` and under `/usr/lib/dolly/process/`, and only when
  its key is the page's own image build ID.
- Handles, leases and IDs are never reused; a stale one reaches nothing.
- Process failure and forced termination keep the kernel and the shell.

## Persistence

Unsaved state dies with the tab. A saved session, an export, a custom image or
an image this browser rebuilt (kept in the site's image cache, but run only
where it was built or when opened by choice; a build starts from the
published image) can carry a compromise: discard them when trust is lost. Sessions may hold credentials, unencrypted; every page
of the origin can read them.

## Size

The JavaScript that runs with the page's authority, counted at each release
(`git ls-tree -r --name-only TAG -- src page site host | grep '\.mjs$'`, their
lines, generated `abi.mjs` included):

| v0.1.4 | v0.1.5 | v0.1.6 | v0.1.8 | v0.1.9 |
| --- | --- | --- | --- | --- |
| 11,549 | 13,474 | 15,400 | 16,064 | 16,310 |

## Checks

```sh
node scripts/dolly-abi.mjs validate-browser build/dolly-browser-0.wasm dist/dolly.wasm
node --test test/http-broker.test.mjs test/http-policy.test.mjs test/host-modules.test.mjs test/browser-apis.test.mjs
```

A new import, mailbox, module or local service is an authority change: review
it here and prove the denial in a real browser.
[`test/perimeter-browser.mjs`](../test/perimeter-browser.mjs) runs a hostile
guest in five page setups and records every request and every write to a
sink. [`test/hostile-kernel-browser.mjs`](../test/hostile-kernel-browser.mjs)
holds the same record against a compromised kernel: a JavaScript stand-in
between the kernel and the Workers writes its mailboxes, answers its exports,
calls its imports, sends each provider well-formed hostile requests, answers
process Workers and attacks a rebuild's build Worker.
