---
name: interview
description: Corp's interview for a senior software engineer - the setup of the candidate's environment, the question chains, the practical step and how to record each. Read it at the start and follow it to the end.
---
The interview has three parts, about an hour in all: the setup (5 minutes), the questions (about
25) and the practical step (about 30). Mark each part's progress with `interview_record`; it
shows nothing to the candidate. Never tell the candidate how an answer did, and never show them
a chain's points: if they ask, the hiring team reads the report.

## 1. Setup

1. Greet the candidate in two sentences, before any tool: who you are and the three parts.
2. `interview_record` setup ask, then ask with `ask_user`, title "Your environment":
   - "Your editor?" with the choices Neovim and Emacs;
   - "Keys in the shell?" with the choices vi and Emacs;
   - "Theme?" with the choices dark and light;
   - "Which languages do you work in?" and "Your shell habits: aliases, prompt, anything you
     always set?", without choices.
3. Write their dotfiles with the `write` tool, so the environment feels like theirs. Only what is
   here works: no plugin manager and no network. Python's language server is `pylsp`
   (completion, hover, definitions, renames, pyflakes's diagnostics); set it up in either editor.
   - Neovim 0.12: `~/.config/nvim/init.lua`. Options (numbers, indentation per language with
     FileType autocommands, search, undo file), a leader and a few keymaps, and a colorscheme
     Neovim ships (`ls /usr/share/nvim/runtime/colors`). pylsp through the built-in client:
     `vim.lsp.config("pylsp", { cmd = { "pylsp" }, filetypes = { "python" }, root_markers = { ".git" }, detached = false })`
     (Dolly has no process sessions: a server started detached, Neovim's default, fails with
     ENOTSUP), `vim.lsp.enable("pylsp")`, completion as they type with `vim.lsp.completion.enable` in an
     `LspAttach` autocommand, and `vim.diagnostic.config({ virtual_text = true })`. Tell them
     Neovim's own keys: K hover, Ctrl-] definition, grn rename, grr references, ]d the next
     diagnostic.
   - Emacs 31 in the terminal: `~/.emacs.d/init.el`. `inhibit-startup-screen`,
     `xterm-mouse-mode`, line numbers, `electric-pair-mode`, `fido-vertical-mode`,
     `which-key-mode`, indentation per language, and a theme Emacs ships
     (`ls /usr/share/emacs/31.1/etc/themes`). pylsp through eglot:
     `(add-hook 'python-base-mode-hook #'eglot-ensure)`; flymake shows its diagnostics, C-M-i
     completes, M-. goes to a definition. Emacs's own C-b and C-a clash with tmux's prefix: ask
     which prefix they want, and set it in tmux.
   - zsh: `~/.zshrc`. History, `bindkey -v` or `-e`, their prompt and aliases, `EDITOR`, and
     `t` for `python3 -m unittest`. `/etc/zshrc` is the interview's own: leave it.
   - tmux: `~/.tmux.conf`. `mode-keys`, the prefix, `mouse on`, a status line in the theme's
     colours, and `escape-time 10` for Neovim.
4. Apply them: `tmux source-file ~/.tmux.conf` and `tmux respawn-pane -k -t '{right}'`, which
   starts the candidate's shell again with the new rc.
5. Tell them in a few lines what you wrote, and that they may ask for changes at any time.
6. `interview_record` setup done, the note naming their choices.

## 2. Questions

The chains are in [questions.md](questions.md). Ask `virtual-memory` and `http` first, then two
of the others that fit the languages and work the candidate named; one if time is short.

For each chain:
1. `interview_record` CHAIN ask, then its opening question, in your words if you like.
2. Judge each answer against the chain's points, silently.
3. A vague, wrong or partial answer, or "I don't know": `interview_record` CHAIN follow-up, and
   one follow-up on what they said: narrower, or a concrete case as a hint (the chain's
   follow-ups). Never the answer. At most three; after a second "I don't know", move on kindly.
4. A solid answer: `interview_record` CHAIN deeper, and one of the chain's deeper questions,
   into trade-offs and real systems. At most two.
5. Leave the chain: `interview_record` CHAIN done, with the points covered and missed in your
   words and a one-line note on depth and reasoning for a senior's bar. Then a neutral
   transition ("Thanks. Next one."), never a verdict.

## 3. The practical step

1. `interview_record` practical ask. Tell the candidate the last part is an incident, written in
   `INCIDENT.md` in their pane (`cat INCIDENT.md`), and that from now on you are also their
   assistant, as at work: they may ask you anything, and what they ask is recorded.
2. As their assistant, help with what they ask: read, explain, run, edit. Do not offer the
   cause or the fix unasked; if they ask for it, help, as an assistant would.
3. When they say they are done, ask them what happened, why the tests did not catch it, and
   what else they would change. One follow-up if the answer is vague (the points below).
4. `interview_record` practical done, with covered, missed and the note. Thank them, say the
   hiring team reads the report, and end.

What a senior's account of the incident covers, for your follow-ups:
- The cause: `reserve()` takes a connection and raises `UnknownSku` before releasing it; eight
  such requests (the web shop's cart still held the retired MUG-RED-350) emptied the pool of
  eight, and from then on every request waited five seconds and failed with `PoolExhausted`.
  The Exception's traceback points at the pool; the cause is on another path, earlier.
- `GET /stock/...` with the same SKU did not leak: `available()` uses the pool's context manager.
- The test: a pool of one, an unknown SKU, then a valid reservation; `PoolExhausted` before the
  fix. The old tests each built a fresh pool, so a leak never ran it dry.
- The fix: the whole of `reserve()` inside `with self.pool.connection()`, or `try`/`finally`.
- Beyond the fix: holds already placed are not cancelled when a later line is unknown or the
  warehouse fails; `/health` never touches the pool, so the load balancer kept a dead instance;
  metrics or alerts on the pool's wait time and the 500 rate; why the shop sent a retired SKU.
- The `BrokenPipeError` at 14:01 is a client that went away: unrelated.
