# The README's second command asks npm for a package called `dolly-build`, which is not ours

- STATUS: CLOSED
- PRIORITY: 260
- TAGS: audit,npm,docs,security

## State

Found by following README.md to the letter in an empty folder, 24 December 2026, at main 069e5a4c0, with the 0.1.11 packages in a strict local registry. Nothing is changed. Still so on round/0.1.12 (edf841846), README.md:30-31.

Branch `fix/readme-npx` (2a088062a), from main, does way 1: text of README.md only; the document tests pass. The commands were not run again from npm. Not merged. GitHub shows the old line until it is merged and pushed.

## The finding

README.md, "In your own page":

```sh
npm install @daugasauron/dolly @daugasauron/dolly-image-default   # and its host modules
npx dolly-build init my-pi git python nvim --model anthropic      # or: an agent as a static site
```

The first line does not install `@daugasauron/dolly-build`. So `npx` finds no command of that name in the folder and asks the registry for the package `dolly-build`, without our scope. Seen: the registry's log holds `GET /dolly-build`, and the newcomer reads `npm error 404 'dolly-build@*' is not in this registry`.

Today it is a dead end. If anybody publishes a package under that name, it is a stranger's program run on the machine of everyone who follows our README: npx asks "Ok to proceed?" in a terminal and does not ask where there is none, as when a coding agent runs it. Whether the name is taken on npmjs was not looked up (no network in this pass).

docs/npm.md is right: it installs `@daugasauron/dolly-build` first, and then npx takes the local one.

The first line stops as well. Its comment "and its host modules" names none, and a page with only these two packages ends in `Failed to fetch dynamically imported module: .../dolly-host-display/module.json`.

## Ways to reconcile

1. (Recommended) README shows docs/npm.md's own lines, `npm install @daugasauron/dolly-build` and then `npx dolly-build init ...`, and for the page only the link to docs/embedding.md. Text only, rebuilds nothing. GitHub shows it at the next push; it need not wait for a release.
2. Besides, the owner publishes an empty `dolly-build` that points to ours, so that nobody else can. It also covers whoever types the command in a folder without the package. An act on npm, the owner's to decide.

## Done when

Every command of README.md, run in order in an empty folder against a registry that holds only our packages, asks for no name outside `@daugasauron/` except true dependencies.

Closed, 27 December 2026. In the release: the README begins with `npx -y @daugasauron/dolly-build`; inside the project `npx dolly-build` is the installed one's command. The plain name `dolly-build` is the owner's to register at the release (owner's word of 26 December).
