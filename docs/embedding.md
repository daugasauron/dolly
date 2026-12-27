# Embedding Dolly

Run an image in a page of your own: `boot()`, the image's directory and the
host modules you give it. To build an image of your own, see
[Dolly from npm](npm.md).

```mermaid
flowchart LR
  R["@daugasauron/dolly<br/>runtime and its own modules"] --> P["your page: boot()"]
  H["@daugasauron/dolly-host-NAME<br/>a device module each"] --> P
  I["@daugasauron/dolly-image-NAME<br/>an image's directory"] --> P
```

```sh
npm install @daugasauron/dolly @daugasauron/dolly-image-default \
  @daugasauron/dolly-host-display @daugasauron/dolly-host-input @daugasauron/dolly-host-save \
  @daugasauron/dolly-host-upload @daugasauron/dolly-host-html
```

Devices beyond those `default` declares, for a page that gives nena (below):

```sh
npm install @daugasauron/dolly-host-gpu @daugasauron/dolly-host-microphone @daugasauron/dolly-host-touch
```

## A page

```html
<!doctype html>
<meta charset="utf-8">
<main id="dolly" style="position:fixed;inset:0"></main>
<script type="module">
  import { boot } from "./node_modules/@daugasauron/dolly/page/browser.mjs";
  import { images, image, modules } from "./node_modules/@daugasauron/dolly-image-default/index.mjs";
  const dolly = await boot(document.querySelector("#dolly"), { images, image, modules });
</script>
```

| Option | |
| --- | --- |
| `images`, `image` | The image's directory and name |
| `modules` | The `module.json` URLs of the modules the page gives; nothing else exists |
| `http` | `{ policy, relays }`: what the sandbox may request ([HTTP](http.md)) |
| `files` | `{ "/path": text or bytes }` written before the program starts |
| `site` | A site serving Dolly's own pages (sessions, docs) |
| `session` | A saved session to open ([sessions](sessions.md)) |
| `recover` | In place of `session`, a saved session, of any version, whose files to take: a fresh start with `files`, and the save's `/home` and `/workspace` under `/workspace/recovered-NAME`; the handle's `recovered` then names that folder |
| `links` | `{ name: { href, text, open } }`: the links out of the page. A program names one (`href@0`); the page offers it in a note of its own, and the user's click there opens it in a new tab. With `open`, a function, the page opens that link by it at once, without the note, while the browser counts a press or key as the user's own |
| `openLinks` | `true` also lets a program give any web address (`href URL`, a click on a link in Pi GPUI): the page's note shows it whole, and only the user's click opens it in a new tab. Off unless given |
| `memory` | `{ kernel, threads }`: the kernel's memory, and the address limit processes start with, which ceils a threaded program's shared memory; bytes, or `"4G"`, `"512M"` ([processes](process-model.md)) |

Where the browser gives shared memories little room (WebKit on iOS), the
kernel takes 4 GiB and processes start with a 512 MiB limit unless `memory`
sets them (`scarceMemory` in [`host/runtime/runtime.mjs`](../host/runtime/runtime.mjs),
which a reload takes); elsewhere the kernel takes 16 GiB and nothing limits processes.

The page chooses the modules and the policy before anything of the image runs
([`page/browser.mjs`](../page/browser.mjs)). The guest's requests need
`http@0`: a page whose `modules` leave it out makes none for the guest. `boot()` resolves to a handle:
`hostModules`, `visibleTerminalText()`, `waitForInteractiveTerminal(pattern)`,
`submit(command)`, and what modules add (`openConsole()` of `console@0`;
`saveSession()`, `sessionName`, `sessionUnsaved` and `recovered` of `snapshot@0`).

`recovered` is the folder that holds a `recover`ed save's files, set once the
sandbox has taken every one of them; where one could not be taken, `boot()`
rejects and the folder is not there. Say that the files came only when it is set.
Files are what is kept: links, programs and settings outside those two folders are not.

## nena: a fixed set, unless you give it

An image's `index.mjs` lists the modules it declares but never nena. Without
it the session's modules are exactly the list, whatever runs inside. To let
the session enable modules itself, give nena by name:

```js
const module = name => new URL(`./node_modules/@daugasauron/${name}/module.json`, location.href).href;
const nena = new URL("./node_modules/@daugasauron/dolly/host/nena/module.json", location.href).href;
const dolly = await boot(element, { images, image, modules: [...modules, nena, module("dolly-host-gpu")] });
```

`nena enable gpu` then gives a program the GPU, or `ENODEV` where the browser
has no adapter.

## Serving

- Serve `node_modules/@daugasauron/` as it lies; no bundler.
- `Cross-Origin-Opener-Policy: same-origin` and
  `Cross-Origin-Embedder-Policy: require-corp`: shared memory needs them.
- `.wasm` as `application/wasm`, `.mjs` as `text/javascript`, `.json` as
  `application/json`.
- A strict Content-Security-Policy works ([test](../test/csp-browser.mjs)):
  `default-src 'self'; script-src 'self' 'wasm-unsafe-eval' blob:;
  worker-src 'self' blob:; img-src 'self' blob:; object-src 'none'; base-uri 'none'`,
  with `connect-src` naming what the HTTP policy admits.

## Look

The terminal's and popups' colours are the page's CSS properties on the
element: `--dolly-background`, `--dolly-color`, `--dolly-accent`,
`--dolly-display-palette-0` to `-15`; the popups' font `--dolly-html-font`
and `--dolly-html-font-file`.

## A picture a program shows

With `html@0`, `<img alt="WORDS" src="data:image/png;base64,...">` given to the `html` command opens over the
terminal with Save and Close. To show it in a place of your own, take the event on boot()'s element; no popup
opens then, and the program goes on:

```js
element.addEventListener("dolly-picture", event => {
  event.preventDefault();
  const { canvas, alt, save, close } = event.detail;
  document.querySelector("#chart").replaceChildren(canvas);
});
```

`canvas` is the picture, with `alt`, the program's words, as its label: show them as text, never as markup. Call
`save()` from a button's click: the browser keeps the PNG. Call `close()` where the visitor closes the picture: the
program's next one is refused for two seconds.
