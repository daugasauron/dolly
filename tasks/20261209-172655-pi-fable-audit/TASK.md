# Fable in Pi audits Dolly from the inside: what an agent misses, on the desktop

- STATUS: CLOSED
- PRIORITY: 295
- TAGS: pi,agents,audit,0.1.11

## Closed, 15 December 2026

Done: the audit was downloaded from inside Dolly, its points fixed on feature/pi-audit (797258bce)
and feature/pi-audit-2 (f6479d2f8), the Opus re-check found eleven of eleven fixed, and the rounds
since built them (11n passed every stage, c9fb364ae). What an agent still lacks is in
work/backlog-audit-2026-12-15.md.

## State (9 December 2026)

Open. The owner, 9 December, after funding a new Anthropic API key (`~/.claude-api`, checked
17:25: claude-fable-5-2 answers from a page origin): "I want you to use fable in pi from within the
environment to audit it. Are there anything missing? Skills/useful extensions/shell syntax etc. The
goal is that it's easy for any agent to understand whats possible and to utilize it fully. Then
download the audit document from within dolly and fix the audit points (if relevant). It's
important that the agent inside the environment realized the power of it, it shouldn't just scratch
the surface." Then: "Do this in the terminal and on the desktop." Then: "Actually, only desktop is
ok since it covers both."

Done on `feature/pi-audit` (merged, 797258bce): the audit (17:42-18:47, $28.63) is downloaded
(`work/evidence-2026-12-09/pi-fable-audit/dolly-audit-desktop.md`, 491 lines) and its points are
judged below. The fixes are c21007567 and cf2e74e66 (packages, rebuilt and tested) and 4bc410683
(Slop and Dolly's commands). A Fable re-check of c21007567 (19:01-19:07, $2.46,
`dolly-recheck-desktop.md`) found seven of nine points fixed, Slop's in a build from the new source
inside Dolly, and two partly; cf2e74e66 fixes those two's leftovers.

Done on `feature/pi-audit-2` (from cf2e74e66): the coordinator, after the merge, "Fix the audit's
remaining relevant points too", each judged below. The owner's Escape (row 2) is f0772dd66; Pi
1.8.0 and the packages' points f0976f30d, f0cf0f55a and bba4137be, rebuilt and tested; the core
sources' 9f52e1a70. The re-check ran on claude-opus-5-5, the owner: "Don't use fable for the final
check. Stick with opus. I want to save some credits." (20:19-20:22, 24 requests, $0.43 at $4/$20
per million, cache reads $0.20; `dolly-recheck-2-opus.md`, `recheck-2-transcript.md`): eleven of
eleven points fixed, cf2e74e66's prompt and skill lines among them, the core sources' in builds
from them inside Dolly (bba4137be came after it). API cost in all: $31.52. Left: the round
(below); then this task closes.

## Done when

- The audit downloaded from inside Dolly, with what Pi tried, what worked, and what an agent lacks
  (skills, extensions, shell syntax, commands, docs, discoverability).
- Each point judged here: fixed (commit, measured in Pi again), or not relevant (why).
- A run in Pi after the fixes finds the fixed points fixed (the last on Opus, the owner's choice).

## The run

Tree `work/pi-audit` (main e24af0c8d), its dist a copy of `work/x11-resize`'s; served by
`scripts/serve-checkout.mjs desktop` on 127.0.0.1:9092 after `scripts/generate-routes.mjs` (which
first needed `dist/static/cyndi/cyndi-console.c` as main has it). A Playwright driver in headless
Chrome (1600x900) worked the page as a user: keys, clicks, pastes beside Dolly, the page's Save,
upload and popup buttons. It logged every request to api.anthropic.com from its body (the new
messages, the usage of each response, the key replaced if it ever appeared: it never did), so the
cost below is the API's own usage, priced at $8/$40 per million, $0.20 cached reads, $10 cache
writes; Pi's footer showed the same figure to the cent.

What it took a user:
- The page sets no HTTP policy (the public site neither): every HTTPS origin is admitted, nothing to
  approve; api.anthropic.com answers a page origin (CORS).
- Ctrl+Alt+Return, then `amy install pi-desktop` in Ghostty: ten packages; amy enabled download@0,
  upload@0 and html@0 itself (`nena` lists them "enabled"). amy says "the environment variables it
  sets apply when the session is next loaded": `PI_PACKAGE_DIR` and `PI_SKIP_VERSION_CHECK` stay
  unset, so the prompt's `$PI_PACKAGE_DIR/docs` was `/docs` and Pi asked pi.dev for its latest
  version (no CORS: failed).
- Pi 1.0.3's catalog has claude-fable-5 and -5-1, not -5-2 (`pi-key ANTHROPIC_API_KEY
  --list-models fable`), and the pi.dev catalog Pi fetches at start lacks it too: without a model
  entry Pi says `Model "claude-fable-5-2" not found for provider "anthropic". Using custom model id.`
  (re-check, 18:59), not knowing its images, thinking or price. It took `~/.pi/agent/models.json`
  with one model on the anthropic provider (5-1's entry, cost 8/40/0.2/10), written by
  `cat > FILE` and a paste: Ghostty's "Potentially Unsafe Paste" dialog comes up for text with a
  newline, and Enter there denies.
- `pi-key ANTHROPIC_API_KEY --model anthropic/claude-fable-5-2:high`, the key typed into the hidden
  prompt by the driver from the file (never on the screen, in a log or a snapshot; no session saved;
  the browser closed after each session).
- A paste right after a copy beside Dolly arrived empty twice (17:40, 18:33); pressing Ctrl+Shift+V
  again a moment later pasted.

First prompt (pasted, 17:42):

```
I want a deep audit of this environment, Dolly, from the point of view of an agent like you: what can an agent here do, and what does it lack to understand and use all of it? You are on Dolly's X desktop, in a Ghostty terminal. Don't scratch the surface. Find out by doing, not only by reading, and keep going: this is a long task, and I would rather you go deep than finish early.

Explore at least:
1. Every command on the PATH and its documentation: `ls /bin /usr/bin`, `man -k`, /usr/share/man/cat*, `NAME --help`, the shell's `help`, /usr/share/doc/dolly.
2. amy's whole catalog (`amy list`, `amy info`): install what you need and try what looks useful.
3. The compilers and runtimes: C/C++, Rust, Go, Zig, Python, JavaScript (janis), TypeScript. Build and run a real multi-file program (several sources, a library or module of its own, a build file, tests) in several of them.
4. git: init, commit, branch, merge, rebase, diff, log, archive, and cloning over HTTP.
5. The network: curl, janis's fetch, python's urllib, git over HTTP. What is allowed and what isn't, and how each failure looks.
6. The shell, Slop, against bash: arrays, [[ ]], process substitution, here-docs, here-strings, functions and local, traps, job control (&, wait, fg, bg, jobs, kill %1), globbing (incl. ** and extglob), arithmetic $(( )), brace expansion, ${var//x/y} and other expansions, read, set -euo pipefail, subshells, nested command substitution, aliases, `source`. For each: works, fails (with what message and status), or silently differs.
7. Files and processes: limits (file sizes, number of files, memory, argument length), signals (kill, trap, timeout), pipes, background jobs, /proc, /dev, /tmp, what survives a reload.
8. The X desktop and its apps, with your desktop_screenshot and desktop tools: open, use and close several programs (the browser, the file manager, the editor, amy's GUI, the System Monitor, others you find or install), and build an X11 program of your own and run it on the desktop and work it.
9. Your own tools here: upload, download, ask_user, show_html. Try each once; I'm the user and will answer.
10. nena (host modules), amy packages and snapshots: what they do, and what enabling a module changes.
11. Anything else you discover.

For each thing, judge how an agent would learn that it exists and how to use it: your system prompt, the dolly skill, man pages, --help, error messages, docs. Note what was hard to discover, missing, wrong (docs that say one thing while the machine does another), surprising, or worse than in a usual Linux shell.

Write the audit as one Markdown file, ~/dolly-audit.md, and update it as you go so nothing is lost:
- what you tried;
- what worked;
- each finding with how to reproduce it (commands and output) and a proposed fix, ranked by how much it would help an agent;
- what would let an agent use this environment fully: skills, extensions, prompt text, commands, docs.
About halfway, offer me a draft with your download tool; when the audit is complete, offer me the final file the same way.

Rules:
- ANTHROPIC_API_KEY is in your environment and every command you run inherits it. Never print environment values (no bare env, printenv, set, export -p, or reading a process's environment); list names only, as in `env | cut -d= -f1`.
- Don't reload the page or end the session, and keep this terminal window open: you run in it.
- Probe limits gently: if the tab runs out of memory, everything is lost, you and the audit with it.
- Bound commands that might hang with `timeout`.
```

During the run the user (the driver) answered the ask_user form, closed show_html, gave upload a CSV,
saved the offered file, and sent three notes: that a bash call hung past its timeout (finding 1),
that Pi had stopped itself with Escape (finding 2), and at $25 that dropping screenshots re-caches
the conversation and the rest should be done mostly by commands. At $26.4 the audit was complete
(382 lines; it tried 7 toolchains with multi-file projects, 340 shell cases, 30 packages, 33 URLs,
nine desktop programs and an Xlib program of its own); a second pass ($2.2) took what it had not:

```
Thank you, the file arrived. A second, shorter pass, about $8 of budget, on what you did not try. Go deeper on:
1. Graphics programs as the dolly skill describes them: build an SDL2 game and a raylib program from `amy` packages and run them on this desktop. Where do they draw (an X window or the page's canvas), do keys and the mouse reach them, and does the skill tell an agent what happens on the desktop?
2. Build systems beyond make: cmake and meson (if amy has them) on a small multi-file C or C++ project, and one more language from the catalog you have not used (lua, ocaml or another).
3. Ladybird as an agent's way to read the web (`--headless=text`), against curl on the same pages.
Rules as before, and two more: don't save the session (Ctrl+Shift+S) and don't reload the page, since your key is in this session's memory. Use at most five screenshots; prefer x11-shot, xdotool and logs. Add what you find to ~/dolly-audit.md as a section "Second pass", move findings in the ranking if they deserve it, and offer the file again with your download tool.
```

Cost: 171 requests, 151,799 output, 31.9 M cached-read and 1.62 M cache-write tokens: $28.63
(`usage.jsonl`). Four of the cache writes, each about 200,000 tokens and $2 to $2.5, came from
desktop.js replacing older screenshots six at a time (finding 4); between them a request cost
$0.06 to $0.09.

The re-check (`dolly-recheck-desktop.md`) was a fresh page, `amy install pi-desktop` of the rebuilt
packages, the same models.json, and a prompt that listed the nine fixed points and asked for a
verdict and evidence each; it took the fixed Slop sources (a tar of slop.c, test.c, echo.c,
printf.c, man.c, help.c) through the upload tool and built them in Dolly. 38 requests, $2.46.

Evidence in `work/evidence-2026-12-09/pi-fable-audit/`: the audit and its first pass, both re-checks,
the driver's transcripts of every request (`transcript.md`, `recheck-transcript.md`, `recheck-2-transcript.md`) and usage,
and six screenshots.

## Its findings, judged

Numbers are the audit's (section 3, then S1-S4 of its second pass).

| # | Finding | Judgment |
| --- | --- | --- |
| 1 | A background program holds the bash tool open past its timeout (`./paint &`: 4 minutes past 120 s) | Fixed, c21007567: the call ends half a second after its shell, later output read and dropped; prompt, skill and `man pi-desktop` say to redirect. Re-check: `sleep 30 & echo started` returns at once, the redirected log keeps the late lines. |
| 2 | The desktop tool aborts its own agent (Escape into Pi's terminal, twice) | Fixed in c21007567 by refusing keys and text while Pi's own terminal had the focus (re-checked), then undone on feature/pi-audit-2 (f0772dd66) by the owner, 9 December: "One caveat - Escape cancelling pi does make sense in my opinion. It might not be super clean but if the terminal is in focus I want escape to behave the same way as it does in native." Keys and text go to the focused window, as a person's; the tool's description and `man pi-desktop` say so, and that Escape in Pi's own terminal stops it. |
| 3 | The prompt and the skill describe another image | Fixed, c21007567 and cf2e74e66: what may be missing and its package (cc, git, curl, zlib, libdolly-display/input, ninja, cmake, meson), chmod, ps, Pi's docs path, `grep '^REQUIRES HOST'`, /proc/memory, the X desktop for display programs. Re-check: every line matches the image (it built and ran the skill's sdl2-x11 command); its four leftovers fixed in cf2e74e66 (file's tar is 4bc410683), the X desktop's lines right in the Opus re-check. Not relevant: generating the prompt per image (one prompt says where things may be missing); the docs' links to sources outside the image (the documents serve the repository too). |
| 4 | Screenshots: memory and money | Money fixed, c21007567: older screenshots go forty at a time (each drop re-caches the whole conversation: $2-2.5 at 200,000 tokens, measured four times; a kept one is a cached read). Memory: not relevant as stated: the re-check measured Ghostty at 853,606,400 bytes before and after eight screenshots; the run's growth (854 MB to 1.39 GB) came over 45 minutes of long outputs, not per image. A text-only renderer was tried and removed in cf2e74e66: Pi draws a result's images itself while `terminal.showImages` is on. Smaller images and regions: not done, the coordinates would need scaling, and xdotool answers in text. |
| 5 | Shell differences that give no error | Fixed in 4bc410683: `[[` refused before anything runs (status 2), `readonly`, `$((++x))`, `$((x++))` and `--`, `$(< FILE)`, `echo -e`/`-E` as Bash's, `printf -v` refused, `declare typeset let function shopt mapfile readarray` refused by name; tests against Bash. Re-check: all of it in a Slop built from the source in Dolly; its one note, `for R in ...` with `R` readonly printing a second line, is fixed in 4bc410683 too. `return 300` giving 44 and `nosuch | cat` giving 0 are Bash's and sh's too. |
| 6 | One network error for five causes | Partly: the skill says a redirect without `-L` and `http://` fail the same way. The broker is not changed: its message already names "a redirect", and telling CORS from unreachable would take a second (no-cors) request from the perimeter for every failure. |
| 7 | curl's `-w` expands three variables; `-A` and some headers ignored; refused options | Fixed in 9f52e1a70 (curl): `-w` adds `%{size_download}`, `%{time_total}` and `%{exitcode}` and names an unknown variable; `--proto =https`, `--tlsv1.2`, `--no-progress-meter` and `-#` are accepted, the browser doing so already; `--help` says the browser owns Cookie, Origin and Referer (and User-Agent where it does) and that `-i` and `-D` show the headers CORS exposes. Re-check, built in Dolly: `200 26 0.109030 0`, the unknown variable's line, the options accepted. |
| 8 | "command not found" never names the package | Fixed in 9f52e1a70: `amy which COMMAND` lists the packages whose name or description names it (descriptions name their commands: make in cc's, python3 in python's), status 1 and a line if none; Slop's 127 says `(amy which NAME)` where amy is installed. The index keeps its format, which the amy of today's images reads. Re-check, built in Dolly: `which make` gives cc and make, `which python3` python, the 127 the hint. |
| 9 | Rust vendoring traps | Skill, c21007567: a failed build's `Cargo.lock` first; no fmt or clippy. Fixed, f0976f30d and bba4137be: vendor-crates resolves again a lock that lacks a crate the manifests name, with a line that says so, instead of vendoring nothing; and it vendors a dependency that only a weak feature names (`serde_core?/std`), which Cargo locks: hexyl 0.14 without its lock resolves now (78 crates; `cargo generate-lockfile --offline` on the host, where it had stopped at serde_core). vendor-crates-browser.mjs covers both, 10 of 10 in Chrome and in Firefox. The errno link error: not relevant to Dolly: errno supports Emscripten's target, Rust's here, since 0.3.10, and hexyl's lock pins 0.3.2; the skill says a lock may pin a crate older than the target. |
| 10 | A package's environment applies only after a reload | Pi's docs path fixed (absolute). Fixed in 9f52e1a70: `amy env` prints `/etc/dolly/environment`'s variables as `export` lines, and an install that sets some says `eval "$(amy env)"`. Re-check, built in Dolly: seven lines that `eval` takes. |
| 11 | Python: asyncio subprocesses hang, no ssl/multiprocessing, pip warnings | Skill, c21007567. The hang: fixed in 9f52e1a70 (python) without a libc change: CPython is configured without `waitid`, whose `WNOWAIT` Dolly's libc refuses (`libc/musl/src/dolly/process.c`), so asyncio's child watcher waits with `waitpid`, its fallback. Re-check: with `os.waitid` deleted, `asyncio.create_subprocess_exec` finishes; python-process.py checks it in the round. |
| 12 | Janis: `node:assert` has three functions, no `node:test`, recursion near 900 frames | Skill, c21007567. Fixed, f0976f30d and f0cf0f55a: `node:assert` and `node:assert/strict` as Node's (equality, deep equality one member to one, throws, rejects, match, AssertionError), checked against Node in janis-compatibility.test.mjs; `readline/promises`, which Pi 1.8.0 needs. Re-check: fifteen checks as Node's. `node:test` and the recursion depth: not done, the skill says so. |
| 13 | `x11-shot --help` wrote a PNG named `--help` | Fixed, c21007567. Re-check: usage, no file. |
| 13 | `git commit --amend` opens vi in the tool | Fixed, c21007567: the shell tool sets `GIT_EDITOR=true`. Re-check: amend and `rebase -i` return at once. |
| 13 | A newline typed by the desktop tool is lost | Fixed, c21007567: each is a Return. Re-check: three lines in Mousepad. |
| 13 | `file` says "data" for PNG, zip, tar, PDF | Fixed in 4bc410683 (magic for PNG, JPEG, GIF, PDF, zip, tar); test/commands.test.mjs, not the re-check. |
| 13 | A null read returns 0 | Not relevant: address 0 is valid Wasm memory; the skill says so. |
| 13 | `timeout` leaves grandchildren; `kill -- -PID` | `kill -- -PID` by design: each process is its own group (`libc/musl/src/dolly/exit.c`, docs/process-model.md). `timeout`: not relevant, measured: `timeout 1 slop -c 'sleep 6 & wait'` ends 124 and leaves no `sleep`; the audit's count of one was its own `grep 'sleep 4'`. |
| 13 | `upload EXISTING` asks first | Not relevant: the kernel refuses an existing file before any dialog (`host/upload/kernel.c`); only upload's "choose a file" line comes first. |
| 13 | `icesh list` hangs; a closed Ghostty stays (585 MB); `amy install gpu-window` "I/O error"; `cc -static`, `cc -c a.c b.c`; `clip` busy on the desktop | The closed Ghostty: fixed, f0976f30d: `quit-after-last-window-closed = true` in the desktop's and the personas' Ghostty config (Ghostty's default only on Linux); re-check: a second terminal's ghostty, sh and slop end with its `exit`. `cc -static`: fixed in 9f52e1a70 (the compiler driver: the compiler round), accepted, programs linking archives already. Not relevant: `icesh list` (IceWM's own tool; agents list windows with `xdotool`, as the desktop tool's page says); gpu-window's error (this tree's snapshot of 6 December was stale against sdl2-x11; rebuilt, it installs); `cc -c a.c b.c` (one file a `-c`, as Makefiles compile; the skill says so); `clip` (on the desktop x11-clipboard holds the page's clipboard and X programs copy through it; agents hand files out with `download`). |
| 14 | `man` reads section 1 only, no `man -k` | Fixed: `pi-desktop`'s page moved to cat1 (c21007567; re-check: `man pi-desktop` shows it); `man -k WORD` and `man [SECTION] NAME` in 4bc410683. |
| 14 | Usage-line pages (`foreground`) | `foreground --help` says what it does, 4bc410683. |
| 14 | No list of Slop's builtins or limits | Fixed, c21007567 and cf2e74e66: docs/slop.md; `help` names `[[ ]]`, arrays, declare, let, printf -v, the 63 levels (4bc410683). |
| 14 | `/proc/memory` undocumented | Fixed, c21007567: docs/process-model.md and the skill. Re-check: matches. |
| 14 | sbase's `--help` on stderr; `od -c`, `sleep 1s`, `kill -SIGTERM`, `timeout -s` | Not relevant: sbase is kept as upstream ships it; Dolly's sleep refuses a suffix on purpose. |
| S1 | Graphics on the desktop: sdl2 fails, raylib runs without a window, sdl2-x11's three traps | Skill, c21007567. Fixed, f0976f30d: sdl2-x11's `sdl2.pc` names its archive and every X library, so `cc game.c $(PKG_CONFIG_PATH=/usr/lib/sdl2-x11/pkgconfig pkg-config --cflags --libs sdl2)` builds an X program; SDL says "another program holds the display (on an X desktop, link sdl2-x11)"; raylib warns that it renders to memory and no window shows. Re-check: all three, and an X window of the pkg-config build. |
| S2 | No ctest; `meson test` fails on Python's `start_new_session` | Skill, c21007567. Fixed in 9f52e1a70: cmake builds and installs ctest (round-only: cmake's rebuild reaches Rust's LLVM and Ladybird); `subprocess` accepts `start_new_session` and `process_group=0`, each Dolly process leading its own session and group (re-check: in Dolly; python-process.py in the round). |
| S3 | Lua | No finding. |
| S4 | `ladybird --headless=text` never exits on a failed load | Skill, c21007567: under `timeout 20`. Exiting on the failure: not relevant, upstream's headless mode, and a change to its loop would be a per-program patch. |
| run | Pi 1.0.3 lacks claude-fable-5-2 | Fixed, f0976f30d: Pi 1.8.0 (npm, 3 December), which knows claude-fable-5-2 and claude-opus-5-5; it needed Janis's `readline/promises` and `FileHandle.createReadStream`. `demos/pi/test` 6 of 6 in Chrome and Firefox; re-check: `pi --version` 1.8.0, both models listed. Also upstream-updates' row. |
| run | A paste beside Dolly came out empty (17:40, 18:33) | Not reproduced: eight pastes after a copy, into Slop, `cat` and Pi's editor, all arrived. 17:40's was Ghostty's paste dialog (next row) taking the driver's Enter as Deny; 18:33's stays unexplained. |
| run | Ghostty's "Potentially Unsafe Paste" | Not relevant: Ghostty's own protection (`clipboard-paste-protection`) against a pasted newline running a command at once; a program that asks for bracketed paste, as Pi's editor, never sees it, and agents work with their tools, not the clipboard. Kept as upstream ships it. |

Tests: `npm run test:source` 483 of 483 on 4bc410683 (new: pi-tools' background program and
`GIT_EDITOR`, desktop-tools.test.mjs's focus guard and Return, the Slop cases against Bash, echo
against Bash's, printf -v, file's magic); `npm run test:demos -- pi` 6 of 6 in Chrome and Firefox
after c21007567 and again after cf2e74e66, on dolly-docs, pi-dolly, pi-desktop, pi-runtime, pi-agent
and pi-minimal rebuilt by `DOLLY_BUILD_IMAGES` (then `generate-routes` without it, which restores the
whole registry). No browser test is new or changed.

On `feature/pi-audit-2`, after targeted builds of sdl2, sdl2-x11, cimgui, xorg-server, amy-gui,
system-monitor, desktop, raylib, Janis, Pi's images, vendor-crates and the packages the suites
install: `npm run test:demos` of desktop, sdl2, javascript, slopyard, x11, rust and pi pass in Chrome
and Firefox, but for rust-browser.mjs, whose fixture needs `prepare-codex-sources.py`, not run in
this tree. Five failed first on snapshots stale against the new pins (ClassiCube's, imgui's,
SDL's libraries', TypeScript's, cyndi's: rebuilt, they pass, and desktop-category-apps' six
apps after cyndi, which the first run had not reached) and one on Janis (Node's oracle: a Map
keyed by an object, f0cf0f55a). vendor-crates-browser.mjs, changed, passes 10 of 10 alone in Chrome and in
Firefox. Janis's source tests: assert, assert/strict, readline/promises and the Map against Node.
9f52e1a70: `npm run test:source` 479 of 479; built inside Dolly in the re-check, not in images.

## Left

- Tonight's round. Its seed stage repins the sources this branch leaves to it
  (`update-recipe-pins --sources`): system-build's for 4bc410683 and 9f52e1a70 (Slop, amy, curl
  and the rest of Dolly's commands), python's (config.site-dolly, cpython-subprocess.py, whose
  python-process.py checks `start_new_session` and asyncio there) and llvm-cc's (`-static`, its
  compiler stage); cmake's ctest rebuilds Rust's LLVM and Ladybird. Every image whose pins moved
  here and that this tree did not rebuild (Pi's local images, the games under sdl2, cyndi-sales,
  the personas) rebuilds there. Then this task closes.
