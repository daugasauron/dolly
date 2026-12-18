# Oh My Zsh: the familiar look (symbol prompts, autosuggestions, syntax highlighting) as a package

- STATUS: CLOSED
- PRIORITY: 90
- TAGS: packages,zsh,backlog

## The owner (15 December 2026)

"I want an investigation on how hard it is to add oh my zsh." "Especially what I want is like the
symbol stuff so the prompt looks cooler and the suggestions stuff for commands. I don't use it
personally but I want people to be able to try it and feel familiar with the same 'look'." Then:
"This is not a high priority task so don't do it now, just want to put it on the backlog."

## What is known (from demos/zsh/README.md, not measured for Oh My Zsh)

- zsh 5.9.2 runs in Dolly (`amy install zsh`): line editor, completion, prompts.
- No fork: every `$(...)`, subshell, or background or pipeline function starts a new zsh that sources
  a dump of the shell's state (about 14 ms per `$(...)` in Chromium with compinit's state, October).
  Oh My Zsh themes call `$(...)` at each prompt, so prompt latency is the question.
- Not available: `<(...)`, `>(...)`, `=(...)`, multios, job control. Async prompts and plugins that
  need them must fail cleanly or have a fallback.
- Upstream's installer clones from GitHub, which a page cannot reach (no CORS on git smart-HTTP):
  the likely route is an amy package pinning a release archive, with a default ~/.zshrc.

## The investigation

1. Symbols: powerline themes (agnoster, the powerlevel10k look) and Nerd Font icons. Do the Powerline
   range (U+E0A0-E0D7) and Nerd Font ranges survive the terminal font's subset (scripts/
   fetch-iosevka.sh)? If not, a generic fix (keep the ranges, or a symbols fallback font): core,
   default image.
2. Suggestions: zsh-autosuggestions and zsh-syntax-highlighting, sync and async; per-keystroke
   latency in Chrome and Firefox.
3. powerlevel10k without gitstatusd, and what porting gitstatusd (C++) takes.
4. Startup and per-prompt cost with the package's default .zshrc against plain zsh; generic zsh-port
   fixes (a cheaper `$(...)` state transfer) rather than Oh My Zsh-specific ones.

Done when: `amy install oh-my-zsh` gives the familiar look out of the box, with a browser test.

## Closed (18 December 2026, 18:59)

Not done: zsh's look is not a focus.
