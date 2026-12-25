# Dolly from npm

`dolly-build` builds an image of your own, from packages you install with npm,
into a static site: by default Pi, a coding agent, in a sandbox with the tools
you choose. [The README](https://github.com/daugasauron/dolly#a-sandbox-of-your-own) is the way in: one command
that makes the project, an example, and what one can change. This page is about the rest: a project in a folder
that has a `package.json` already, the site's files, CI, updates. To put an existing image in your own page, see
[Embedding](embedding.md); for a workspace against a company's own model and
services, point your agent at [A workspace for your company](company.md).

```sh
npm init --yes
npm install @daugasauron/dolly-build
npx dolly-build init my-pi git python nvim --model anthropic
npx dolly-build Dollyfile-my-pi site
python3 -m http.server -d site -b 127.0.0.1 8080
```

```mermaid
flowchart LR
  I["init: the project<br/>recipe, page, skills, CI"] --> B["build: the image,<br/>in a headless browser"] --> S["site/<br/>a static site"]
  A["add: more packages"] --> B
```

After `npm install`, nothing is downloaded: the build, its browser and the
site read `node_modules` and each other alone. A build that changes only
`public/` keeps the image and takes seconds.

`npx dolly-build start Dollyfile-my-pi site` builds, serves the site on 127.0.0.1:8080 and builds it again when a
file changes. `npx dolly-build check site` opens it in a browser and ends with 0 if the sandbox started; with
`--ask "QUESTION"` also only if its agent answered. In a folder `init` made, they are `npm start` and `npm run check`.

## The project

| File | |
| --- | --- |
| `Dollyfile-my-pi` | The image: `HTTP` rows (what it may request), `INSTALL` rows, your own commands, ENTRY |
| `public/agent/`, `public/skills/`, `public/workspace/` | Written into the sandbox at each boot: Pi's instructions, model and extensions, its skills, the project |
| `public/main.mjs`, `index.html`, `theme.json` | The page and its look |
| `public/saves.mjs` | The line with Save, where the recipe has `REQUIRES HOST snapshot@0` |
| `.github/workflows/my-pi.yml` | The same build in CI |
| `site/` | The site |

## The site

Dolly, the image's index and the modules your pages start are in a folder named by the digest of all it holds,
and the build writes that name into the pages: a browser that still has files of the last version never mixes them
with this one's.

| In `site/` | |
| --- | --- |
| `index.html`, `page.css`, `theme.json`, `workspace/`, all else of `public/` | Where you put it. `fetch("./theme.json")`, `<img src>` and a service worker work as before |
| `0f3a.../main.mjs` | Only here: what a page starts with `<script type="module">` |
| `0f3a.../dolly/`, `dolly-host-*/`, `image/` | Only here: Dolly, the host modules, the image's index |
| `0f3a.../helper.mjs`, `art/plan.png` | Copies: every script of `public/`, and what a script names with `import` or `import.meta.url` |
| `image/dist/packs/` | The image's data, each file named by its digest: a new version fetches only what changed |

- In a module, `import "./dolly/page/browser.mjs"` and `import "./helper.mjs"` stay as they are. Anything else that
  names Dolly, the image or the page's module needs `new URL("./dolly/...", import.meta.url)`; a worker that imports
  them starts with `new Worker(new URL("./worker.js", import.meta.url), { type: "module" })`. The build stops at a name
  it sees would not be found, and says what to write. It cannot see one your code puts together from parts.
- `Cache-Control`, where your server lets you say it: `max-age=31536000, immutable` for the folder of 16 letters and digits
  and for `image/dist/packs/`, `no-cache` for all else. A page of your own fetches its files with
  `{ cache: "no-cache" }`, as `init`'s does, for servers that say nothing.
- Upload the new folder and `image/dist/packs/` first, then the rest, `index.html` last, and delete the old folder and
  packs later. With two servers, both have the new folder before either has the new `index.html`; build once and
  copy, since two builds of an image differ in its files' times and so in the folder's name.
- A tab left open while the site is replaced goes on, but what it has not loaded yet is gone with the old folder:
  `amy install` ends there in an error until the page is loaded again.

## Tools

A tool is a package, built inside Dolly from upstream source. `add` installs
more and writes their rows:

```sh
npx dolly-build add my-pi jq sqlite
```

`git`, `git-http`, `python`, `numpy`, `pandas`, `matplotlib`, `nvim`, `cc`, `jq`,
`sqlite`, `less`, `tmux`, `clip`, …: `npx dolly-build init` with no name lists
them. A package's host modules come with it: `add` writes their `REQUIRES HOST` rows.

## The network

The recipe's `HTTP` rows are the only requests the sandbox may make; the page
enforces them in the browser ([HTTP](http.md)). `init` admits the
model provider you name, and without `--model` nothing at all; `npx dolly-build
add my-pi --model openrouter` adds another.

A row names an address, not whose account it is. Through a public model's
address, or any host that many customers share, a hostile page or document can
have the agent send your files out with the attacker's own key. A company
therefore takes one row, to a gateway of its own that holds the key and drops
the one the sandbox sends. A comment in `Dollyfile-my-pi` shows that row; the
model behind it goes into `public/agent/models.json`. `npx dolly-build add my-pi
--model ID@ADDRESS` writes both, for an address that speaks OpenAI's chat completions.

Git clones, fetches and pushes with `git-http`, through a row for its remote,
such as `HTTP GET POST https://git.example.com/* git-protocol`; the remote
answers CORS for the page's origin, as a backend does (below).

A build is yours to trust: its steps' requests go through Node and reach
what your machine reaches. Its browser keeps its OS sandbox; where the
machine has none to give (a container without user namespaces),
`--no-browser-sandbox` builds without it.

## An agent in place of a frontend

Give Pi your instructions, skills that describe your API, and an `HTTP` row
for that API:

| | |
| --- | --- |
| `public/agent/AGENTS.md` | Instructions for every session |
| `public/skills/NAME/SKILL.md` | A skill: the endpoints, when to use them |
| `HTTP GET POST https://api.example.com/api/* authorization` | The backend it may reach |

Your backend answers CORS for the page's origin and takes bearer tokens:
requests carry no cookies. None of these files is a secret: Pi's tools, and
its model, can read them.

## Packages the site offers

A Dolly package in the project's `package.json` that the recipe does not `INSTALL` stays out of the image and
goes into the site: `amy install NAME` in a session gets it from there, whatever the `HTTP` rows admit. An
agent can then install a large program (`gridcraft`, `ladybird-whitney`) when a job needs it.

## Serving and CI

- Any static server serves the site from any path. Where the host sends no
  isolation headers (Python's server, GitHub Pages), the page isolates itself
  with `coi-serviceworker.js`.
- The workflow runs `npm ci`, installs Playwright's Chromium and builds; it
  ends with a commented `deploy` job for GitHub Pages.
- Inside a product of yours: [A sandbox in your product](product.md) has the frame, the headers, keys and saves.

## Updating

```sh
npm install --save-exact @daugasauron/dolly-build@VERSION
npx dolly-build add my-pi
npx dolly-build Dollyfile-my-pi site
```

`add` installs every package at that version and writes the recipe's pins
again ([`scripts/dolly-build.mjs`](../scripts/dolly-build.mjs)).
