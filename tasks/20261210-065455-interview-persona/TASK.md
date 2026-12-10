# Interview persona: a coding-test sandbox (Neovim or Emacs, an agent that sets up dotfiles, question chains, a debugging task) and its video

- STATUS: OPEN
- PRIORITY: 180
- TAGS: demo,pi,agents,recording

## State (10 December 2026, 18:23)

Phase 1 is written on `feature/interview-persona` (`work/laneb-interview`). No image is built yet:
round 11b holds the machine until tomorrow morning.

- `demos/personas/interview/`: the recipe, the page, Pi's skills (`interview`, with
  `questions.md`, and `sandbox`), the extension `public/interview.js`, the sandbox's reporter
  `public/interview_events.py`, the exercise `public/workspace/stock-service/`, and the browser
  test `test/interview-browser.mjs` (model scripted).
- `demos/personas/company/hiring.py`: Corp's hiring service on 127.0.0.1:9107. The page is on
  9106; 9104 was taken on this machine.
- The exercise: stock-service holds warehouse stock for orders through a pool of 8 keep-alive
  connections. `reserve()` raises `UnknownSku` before it gives its connection back, and the web
  shop's stale cart sends a retired SKU. After eight of those requests, every request waits 5 s
  and fails with `PoolExhausted`, while `/health` stays green. Its 12 tests pass, and none runs
  the pool dry. The log (2,259 lines, 9 December 13:58-14:47: the first outage, a restart, the
  second, and a `BrokenPipeError` that has nothing to do with it) was written by running the
  service's own code on a simulated clock. Its tracebacks are the code's real ones
  (`work/evidence-2026-12-10/interview/make_log.py`), so a change to the code means writing the
  log again. The skill holds what a senior's account covers.

Decisions taken:
- **The model goes through the hiring service.** The page admits two rows and nothing else:
  `POST 127.0.0.1:9107/api/v1/chat/completions` and `/api/events`. The service adds the
  company's key (`--key-file`) and replaces the model the request names with its own `--model`.
  The candidate is not the key's owner, so no key is in the tab. The service is also where a
  test points the model at a script (`--model-url`). It refuses requests after 600 of them.
- **Events from the sandbox** go over the `/api/events` row, through http@0. Pi's extension
  sends its messages with their `interview_record` calls, its tool calls and the form's answers.
  It posts them one after another, so they arrive in order, and it opens the interview itself,
  so the opening is not counted as the candidate's. `interview.pth` reports each unittest run
  inside the exercise: who ran it (`INTERVIEW_ACTOR` is set in Pi's processes), what passed,
  what failed and why, and the digests of the Python files it ran against. A watcher started at
  boot sends the files as deployed, each save after that, and the command lines that
  `/etc/zshrc` writes to a spool. Every time in the report is the service's clock.
- **Events from the page** (the coordinator approved, 17:45): focus, blur and the size of each
  paste, never its text. They come from the persona's own `main.mjs`, sent to
  `/api/page`, a path no HTTP row admits, so the sandbox cannot forge them. Nothing in the core
  changes. The bar's Paste button fires no paste event, so its pastes are not counted (written in
  the README).
- **The service runs no candidate code.** Rerunning the tests on the host would run code that the
  sandbox wrote, outside the sandbox. Instead the report holds the final diff, for a human to
  run elsewhere.
- **The order of the practical step** comes from the test runs. A test the exercise did not come
  with that fails against the deployed code, then passes with every other test against changed
  code, reads "Reproduced first". The other cases are "reproduced, not fixed", "test after the
  fix", "no reproduction", "no new test" and "no test ran". Each was checked with synthetic
  events.

Checked on this machine without a browser (scripts and the example report are in
`work/evidence-2026-12-10/interview/`):
- A mocked interview (`simulate.py`) ran hiring.py, the watcher and the test hook on a copy of
  the exercise. Its report (`report-simulated.md`) says "Reproduced first", with the diff.
- The relay streams the answer back in pieces, sends the key and the company's model, answers
  CORS, and returns 502 when the provider cannot be reached.
- `interview.js` ran in the real Pi 1.8.0 (`pi_check.py`: npm's package on this machine, RPC
  mode) through the relay to a scripted model. Pi opened the interview itself, its records came with its messages,
  in order, and only the candidate's message was reported as a prompt.

The coordinator's decisions (18:20) on what phase 1 left open, and what was done at 18:23:
- **Emacs and zsh go to npm.** `config/npm-images.txt` lists both. Until 0.1.11 is on npm they come
  from a local registry, as the first persona sandboxes did (`work/personas/npm`, packed from
  `work/sandbox-pkg`); the README says how.
- **A language server: the `python-lsp-server` package** (`demos/python/`). It holds pylsp 1.15.0
  and the pure-Python wheels it imports, from PyPI, installed by pip: python-lsp-jsonrpc, Jedi,
  parso, pluggy, docstring-to-markdown, importlib_metadata 8.9 (10.x needs lazy-importer), zipp,
  typing_extensions, and pyflakes for diagnostics. ujson and black are left out: the json module
  stands in for ujson, and pylsp runs black only when it finds the command. On this machine's
  Python 3.14, those ten wheels, installed with `--no-deps`, passed
  `demos/python/test/fixtures/pylsp-session.py`: Jedi completed `json.du` to `dumps`, and
  pyflakes flagged an undefined name. The package is listed for npm and for the site, its pins
  are in `source-pins.sh`, its upstreams and licences are recorded (docstring-to-markdown is
  LGPL-2.1-or-later and ships as its own source), and `python-data-browser.mjs` installs it and
  runs that session. It is not built yet (phase 2, on round 11b's images).
  - The skill writes the setup for both editors. Neovim uses `vim.lsp.config`/`vim.lsp.enable`
    with completion on `LspAttach`. Emacs uses `eglot-ensure` on `python-base-mode-hook`.
  - The persona test checks Neovim with Pi's `init.lua`: `nvim --headless` on a Python file
    waits until pylsp is initialized. With the host's Neovim 0.12 the check passes with pylsp on
    PATH and fails without it.
- **Scoring stays in the tab for the demo.** The README now gives the real deployment's design:
  the server grades against a rubric the tab never sees and reruns the tests in a sandbox of its
  own. The service never runs the candidate's code on the host.
- **The model:** `anthropic/claude-sonnet-5.5` through OpenRouter by default. The comparison with
  the local Qwen goes through `--model-url` in phase 2. ~/.openrouter expires at 08:17 on
  11 December: without a valid key when one is needed, tell the coordinator and do not work
  around it.
- `!` commands typed into Pi count as Pi's test runs (Pi's environment): accepted as is.

Phase 2, when round 11b's images are served:
1. Build `python-lsp-server` on them and run the python-lsp-server part of python-data-browser.
2. Pack emacs, zsh and python-lsp-server with the rest into a local registry, and in the persona
   run `npm install`, `npx dolly-build add interview` and `npm run build`.
3. Run the persona test 10 of 10 alone per browser.
4. One live session, then the model comparison.
5. The video.

## The owner's request (10 December 2026)

"I want to file this as a task, to create a demo coding test image, and also a video for it,
packaged similar to the other "persona" Dollyfiles. I want it to be linux like with neovim/emacs
(users choice), an agent that can help do some simple setup of the environment (to generate
whatever dotfiles that make you feel at home), some sample questions like "What is virtual
memory?", "What's the difference between HTTP1 and HTTP2?" and the if the user doesn't know or say
something vague it can ask follow up questions on the initial answer, so each question is a
"chain". Then end with some simple coding test, or environment troubleshooting step, like "find the
Exception in the log and fix the bug"."

Before that, the owner asked how to hide results and evaluation from the candidate, and whether a
submitted markdown/stats report could be cheated. The answer, given in the session:
- Anything in the tab is the candidate's: tests, rubrics, the assistant's prompt and skills.
- So the report is the server's. The page streams raw events (edits, commands, test runs,
  assistant prompts, pastes, focus changes) with server timestamps. The server writes the report
  and reruns the tests on the final snapshot (`snapshot@0`).
- Allowing the assistant and grading its use removes the largest cheat.
- The report is evidence for a human follow-up, not a verdict.

## The role

The owner, 10 December: the target is a "senior software engineer" role. That sets the depth
throughout:
- The chains go past the definition into trade-offs and real systems. For example:
  - virtual memory, then page faults, TLB misses, overcommit and the OOM killer;
  - HTTP/1.1 against HTTP/2, then head-of-line blocking, why HTTP/3 moved to QUIC, and what a
    proxy or load balancer changes.
- Other chains in the same spirit: concurrency, databases (indexes, isolation levels), debugging
  in production, a small system design question.
- The practical step is an engineer's day, not a puzzle: read the logs, find the cause (an
  Exception from a race, a resource leak or a bad config), fix it, and say why.
- The report scores depth, reasoning and how the assistant was used, for a senior's bar.

## The persona

`demos/personas/interview/`, packaged like the other four (`demos/personas/README.md`): an npm
project that `dolly-build` builds into a static site, served with `python3 -m http.server`. Its
recipe's `HTTP` rows are everything the page lets the agent reach: the model, and the report
service.

1. **Setup.**
   - The candidate chooses Neovim or Emacs.
   - The agent (Pi, with an interviewer skill) asks a few questions: keys, theme, languages, shell
     habits. It writes the dotfiles (init.lua or init.el, the shell's rc, tmux.conf) so the
     environment feels like home, and shows what it wrote.
   - Language servers for the task's language are installed by amy.
2. **Question chains.**
   - A small question bank, for example "What is virtual memory?" and "What's the difference
     between HTTP/1.1 and HTTP/2?".
   - Each question is a chain: when the answer is vague, wrong or "I don't know", the agent asks a
     follow-up on that answer (narrower, or a hint) for a few links, then moves on.
   - The bank holds each question with the points a good answer covers. This is a demo: in the
     tab, the points are the candidate's to read (see above).
3. **The practical step.**
   - A small service (Python or another language Dolly has) fails. Its log holds an Exception.
   - Its existing tests pass: none covers the bug. A test that covered it would have caught it
     (the owner, 10 December).
   - The clean way, and what the step asks for:
     1. find the Exception in the log, and its cause;
     2. write a test that reproduces the failure, and see it fail;
     3. fix the code;
     4. see the new test and the old ones pass.
   - The report records the order from the events: the new test's failing run before the fix,
     then its passing run. A fix with no test, or a test written after the fix, shows as such.
   - The assistant may help. Its use is part of what is recorded.
4. **The report.**
   - The page sends events as they happen to a local fixture service that stands in for the
     company's server (as `demos/personas/company/` does for the coder).
   - The service writes the markdown report and the stats: time per chain, follow-ups needed,
     commands and test runs, assistant prompts, pastes.

## To decide

- The model:
  - an API model (the personas use OpenRouter, whose key here has expired; ~/.claude-api is
    Anthropic's);
  - or a local one through WebGPU (pi-local: Qwen at several sizes, measured on 10 December).
  - Try the chain quality of a local model before choosing; the owner suggested a local GPU agent.

## Video

- A video of one candidate's session, recorded like the persona videos
  (work/videos-2026-12-06-sandboxes, work/videos-2026-12-06/README.md):
  - the editor chosen and the dotfiles made;
  - two question chains, one with follow-ups;
  - the Exception found, a test that reproduces it failing, the fix, and the test passing;
  - the report at the end.
- No key in any frame or log.

## Done when

- The persona builds and runs with `npm install`, `npm run build` and `npm start`, as the others
  do, and demos/personas/README.md lists it.
- A browser test covers setup, one chain with a follow-up, the reproducing test, the fix and the
  report, 10 of 10 alone per browser (the model mocked where the persona tests do so).
- The video is in a work/videos-DATE/ folder with its READY.log line.
