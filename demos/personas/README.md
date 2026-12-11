# Personas

Five sandboxes of an agent at work, each an npm project that `dolly-build` builds from Dolly's
packages into a static site, served with `python3 -m http.server`. The point of each is what its
agent may reach: the recipe's `HTTP` rows are every request the page lets it make
([docs/npm.md](../../docs/npm.md)).

| Persona | The agent | What it may reach |
| --- | --- | --- |
| `coder` | Pi in tmux beside the developer's shell (Neovim with vim-fugitive), with skills for the company's Git, wiki and tracker. It asks the developer when a task leaves a choice open, and stops for review before it pushes | The model; Corp's Git (clone, push), wiki (read) and tracker (`company/`) |
| `office` | Pi on a desktop of GridCraft, WordCraft, DeckCraft and a terminal, with a skill for the three apps | The model; the World Bank's indicators and the ECB's rates, read only |
| `classroom` | "Ask the tutor", Pi with a skill that answers only about CSS layout and never types for the student, beside Ladybird | The model; Flexbox Froggy and Grid Garden |
| `analyst` | Pi in cyndi's console, with cyndi's skill and an analysis skill | The model; the company's shared folder, read only (`analyst/share/`, made-up data) |
| `interview` | Corp's interviewer for a senior engineer, Pi in tmux beside the candidate's zsh. It writes their dotfiles (Neovim or Emacs, with pylsp), asks question chains with follow-ups, then sets an incident (`stock-service`: find the Exception in the log, reproduce it in a test, fix it), where it is also the candidate's assistant | Corp's hiring service alone (`company/hiring.py`): the model through it, with the company's key, and the interview's events |

## Run one

Node 22, Python 3 and Chrome:

```sh
cd office                # or classroom, analyst, coder, interview
npm install
npm run build            # dolly-build: the image, in a headless browser
npm start                # python3 -m http.server: http://127.0.0.1:8080/ (coder: 9103, interview: 9106)
```

Pi asks for an OpenRouter key at a prompt that does not show it. The key stays in the tab and goes
to openrouter.ai alone.

The analyst's shared folder, before `npm start`, with upstream rclone 1.75 or later
(`analyst/serve-share.sh`, as [rclone](../rclone/README.md) serves one):

```sh
./serve-share.sh share   # WebDAV, read only, at http://127.0.0.1:9112/nordwind/
```

The coder's company, before `npm start`. Chrome resolves `*.localhost` to this machine; the
services answer CORS for `http://127.0.0.1:9103` alone (`CORP_ORIGINS` names others):

```sh
python3 ../company/seed.py ../company/state                  # repositories and tasks, afresh
python3 ../company/git_server.py ../company/state/repos &    # http://git.corp.localhost:9100/
python3 ../company/wiki_server.py ../company/wiki &          # http://wiki.corp.localhost:9101/
python3 ../company/tracker.py ../company/state/tasks.json &  # http://tasks.corp.localhost:9102/
```

The interview's hiring service, before `npm start`, a fresh STATE for each candidate. The
interviewer's model requests go through it to OpenRouter with the key of `--key-file`, so the
interview sandbox holds no key; it answers CORS for `http://127.0.0.1:9106`. Its report is at
http://127.0.0.1:9107/, written as the events arrive:

```sh
python3 ../company/hiring.py ../company/state/interview-1 --key-file ~/.openrouter &
```

- The sandbox reports what it does: Pi's extension (`interview/public/interview.js`) its
  messages, tools and records; `interview_events.py` each unittest run, each save in the
  exercise and each zsh command line. The page reports what the sandbox cannot see, on a path no
  HTTP row admits: the tab's focus and the size of each paste. A paste by the page's Paste button
  (touch screens) fires no paste event and is not counted.
- Everything in the tab is the candidate's to read and change, the question bank and the tests
  included: the report is evidence for the interviewer's follow-up, not a verdict. Here Pi judges
  the answers in the tab, since its follow-ups need the points anyway. A real deployment would
  keep the judging on the server: it grades against a rubric the tab never sees, and reruns the
  tests in a sandbox of its own. The service never runs the candidate's code on the host.
- Until 0.1.11 is on npm, its `emacs`, `zsh` and `python-lsp-server` packages come from a local
  registry, as the personas were first tested: `node scripts/package-npm.mjs OUT` in a checkout
  whose `dist/` holds the images, `node scripts/npm-registry.mjs OUT`, then `npm install` with
  `npm_config_registry` naming it.
- `node interview/test/interview-browser.mjs` runs an interview with a scripted model, after the
  build.

After a release, `npx dolly-build add NAME` repins a recipe to the packages `npm install` put in
`node_modules`.
