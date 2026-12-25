# A sandbox of one's own from one readme on GitHub

- STATUS: OPEN
- PRIORITY: 300
- TAGS: npm,docs,release

"The npm packaging for agentic sandboxes, documentation etc. It should be enough to point at ONE readme file on github to be able to
spin up a customized sandbox quickly." (the owner, 25 December 2026; number 5 of `tasks/20261225-074124-next-version`)

Branch `next/npm`, not merged. The readme is the repository's own: its address is the one people have, and the one an agent is given.

## What stopped a reader

Only README.md of origin/main and the packages of 0.1.11, in a box without network but for a registry on the PC (25 December):

- Its lines ended in a 404: `npx dolly-build` asks npm for `dolly-build`, a name that is not ours, where `@daugasauron/dolly-build` is not installed.
- `npm install` in a folder without a package.json installs into the nearest project above. It emptied this checkout's own `node_modules`.
- Nothing said how to build, serve or use the result; a model of one's own was nowhere (0.1.12 has it, as commented rows).
- The agent's instructions were rows of the recipe, so a change of a word built the image again.

## What changed

- `npx -y @daugasauron/dolly-build init NAME` makes the folder NAME, a project with `npm start`; `dolly-build serve`; `public/agent/` holds the
  instructions, the model and the extensions, read at each load; a sentence over the prompt says what to do; a build stops at a file with a key.
- `test/npm-browser.mjs` runs the README's commands and its example's files.

## Measured

25 December, 07:54 to 07:58, one run each, npm's cache empty, the packages from a registry on the PC, other builds beside it:

| | |
| --- | --- |
| From the first line to a served sandbox with Git and Python | 62 s |
| The README's example (Git, jq, a gateway's model, an API) | 27 s |
| Other instructions, `npm run build` | 0.8 s |
| One more tool, `add` and `npm run build` | 24 s |
| Node modules, and the site, of the example | 82 MB, 39 MB |

By the clock, 10:00 on 25 December, one run, the README's example with its stand-in model, five other jobs beside it: `init` done after 5.0 s,
served after 28.7 s, first answer and browser closed after 40.3 s. Then, with `npm start` running: sqlite added 26.7 s, a file of one's own 1.8 s,
OpenAI added as a model 25.9 s. npm would fetch 33 packages, 41.5 MB.

`npm run check` came with it (0 or 1, with `--ask` also the agent's answer), and `npm start` builds again when a file changes.

## An agent with only README.md

25 December, Qwen 3.5 4B on the graphics card, no key, no internet, a stand-in for the model of the sandbox, 200 seconds; one run each:

- 10:16: read everything, then wrote the recipe by hand; `add` refused it nine times in the same words. Since then `add`, `init`, `start` and the
  build say what to do instead.
- 10:26, the README saying "init first" in a sentence: invented every file.
- 10:33, the command in a block of its own there: `init` first, the rows, instructions and file right; no `apiKey` in models.json, so no answer. With
  that line it answered. Since then `--model ID@ADDRESS` writes the row and the file, and the build prints what either lacks.

`docs/product.md` is for a sandbox inside a product. In a frame at the page's own address it started in Chromium, Firefox and WebKit when the
page around it is isolated, in none when it is not; from another address in Chromium and WebKit.

## Open

- Done when an agent that has README.md alone makes a sandbox, and the packages' browser test passes in Chrome and Firefox.
- The README on main must fit what npm has: it goes there with the release that holds these packages.
- Most tools Dolly shows are not on npm (`tasks/20261224-025313-most-tools-are-not-on-npm`).
