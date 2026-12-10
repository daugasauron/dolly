# Interview persona: a coding-test sandbox (Neovim or Emacs, an agent that sets up dotfiles, question chains, a debugging task) and its video

- STATUS: OPEN
- PRIORITY: 180
- TAGS: demo,pi,agents,recording

## State (10 December 2026)

Open, not started.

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
