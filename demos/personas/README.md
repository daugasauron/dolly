# Personas

Four sandboxes of an agent at work, each an npm project that `dolly-build` builds from Dolly's
packages into a static site, served with `python3 -m http.server`. The point of each is what its
agent may reach: the recipe's `HTTP` rows are every request the page lets it make
([docs/npm.md](../../docs/npm.md)).

| Persona | The agent | What it may reach |
| --- | --- | --- |
| `coder` | Pi in tmux beside the developer's shell (Neovim with vim-fugitive), with skills for the company's Git, wiki and tracker. It asks the developer when a task leaves a choice open, and stops for review before it pushes | The model; Corp's Git (clone, push), wiki (read) and tracker (`company/`) |
| `office` | Pi on a desktop of GridCraft, WordCraft, DeckCraft and a terminal, with a skill for the three apps | The model; the World Bank's indicators and the ECB's rates, read only |
| `classroom` | "Ask the tutor", Pi with a skill that answers only about CSS layout and never types for the student, beside Ladybird | The model; Flexbox Froggy and Grid Garden |
| `analyst` | Pi in cyndi's console, with cyndi's skill and an analysis skill | The model; the company's shared folder, read only (`analyst/share/`, made-up data) |

## Run one

Node 22, Python 3 and Chrome:

```sh
cd office                # or classroom, analyst, coder
npm install
npm run build            # dolly-build: the image, in a headless browser
npm start                # python3 -m http.server: http://127.0.0.1:8080/ (coder: 9103)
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

After a release, `npx dolly-build add NAME` repins a recipe to the packages `npm install` put in
`node_modules`.
