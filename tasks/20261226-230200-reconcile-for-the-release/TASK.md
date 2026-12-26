# Everything since 0.1.11, gone through and brought to a release

- STATUS: OPEN
- PRIORITY: 400
- TAGS: release,0.1.12

The owner, 26 December 2026, 23:02: "I want you to stop all subagents (after they finish their current work) and do the rest of the work
in this session only. Work methodically and organize the tasks in tatr. The current goal is to reconcile towards a release. I want you to
go through everything that's happened since the last release and review if it makes sense and if anything was missed."

This task leads. What the owner said of the preview stays in 20261226-181200-owner-review-of-the-preview, word for word.

## State (26 December, 23:03)

Six agents (R4, 01, 02, 03, 05, 10) finish what they had in hand, write `work/swarm/handover/NN-last.md`, and end. No new ones.

## The review, in this order

1. **The owner's words.** Every message since 0.1.11 (22 December) against what was done: done, open, or dropped by the owner. What was missed gets a line here.
2. **Branches.** 489 branches with a commit since 20 December are not in `round/unlock`: each is merged under another name, dropped for a reason, for the next
   version, or missed.
3. **The code that goes in.** 1,629 commits and 2,434 files since v0.1.11, by area: core and contracts, host modules and the browser's perimeter, libraries, packages, demos, the
   site, npm, docs, tests. Does it make sense, is it needed, is it tested?
4. **Packages.** The catalog against 0.1.11's: nothing may be missing but what the owner dropped.
5. **Tasks.** 379 open: closed with evidence, moved to the next version, or in this release.

## Then the release

Merge the handed-over branches, one frozen tree, the images, the tests in Chrome and Firefox, the site and the npm packages, the candidate for the owner. Merging to
main: told to the owner first. Tag, push, publish and deploy only on the owner's word.

## 1. The owner's words since 0.1.11, against the release branch (23:05; 106 messages read)

Commits are of `round/unlock`. "Shown" means that it has been seen working on a built image.

| Asked | State |
|---|---|
| Company sandboxes from npm, one README an agent can follow (22, 25 Dec) | in: `docs/company.md`, README's "A sandbox of your own", `dolly-build init`. Open: the README followed by a stranger on the final packages |
| Unlock the hardware; all processors, not 4 (25 Dec) | in: 56 programs on the card, `nproc` from the browser |
| A host module for how the phone is held (24 Dec) | in: `motion@0`, with a test. No released demo uses it |
| Our old demos out of the code (25 Dec) | in: Slopyard, Airtime, Truck Town, personas, Studio and the others. **Missed:** the demos dropped on 26 Dec still have their folders and recipes in the branch, below |
| Shorter build cycles (25 Dec) | part: 20261225-080100-short-cycles |
| Landing: smooth, everything reachable, opens in a window (25 Dec) | in; judged by the owner on 9600 |
| A dropped file opens the upload (25 Dec) | in, c357095fc |
| Pi GPUI's "+ project" (25 Dec) | in, f27f42b9b |
| Save-session screen in Dolly's colours (25 Dec) | in |
| Text editor in the workspace (25, 26 Dec) | Geany; Zed is 20261226-214500-port-zed, next version |
| Libraries and command-line tools shown, not only applications (25 Dec) | in: enya's guide |
| cyndi reworked (25 Dec) | in; "New cyndi is perfect" |
| Demo videos that were missed (25 Dec) | **open**: which films, the owner picks; no upload before that |
| Links in Pi GPUI open a tab, the agent writes them so (26 Dec) | in, `href@0`; to be pressed once on the final images |
| cher's bar has its own ground (26 Dec) | in, fd517c821 |
| X11 desktop under Start, once (26 Dec) | in |
| Lean and every package stay (26 Dec) | in: against 0.1.11's list only the demos the owner dropped are missing. **Open:** no page has checked a proof on tonight's images |
| Neovim slow in cher (26 Dec) | measured three ways, not reproduced; the final comparison is open |
| House: "did not come" (26 Dec) | was the preview's stale packages; every picture opened in both browsers. To repeat on the final images |
| House: no Christmas, no sweep (26 Dec, 22:59) | **open**, mine: `swarm/house-demos`; code city and twenty lines need a window mode |
| Dominoes, six worlds, twenty lines made simple (26 Dec) | in; six worlds starts in Tokyo: with 05 |
| Code city: no captured mouse, the cannon, simpler (26 Dec) | with 10, `swarm/city-cannon` |
| Rising city: scrollbar, window, "Try it", real rebuilds, more projects (26 Dec) | with 02; more projects are in |
| Every byte: zoom to a byte, terminal (26 Dec) | in |
| Pi in a terminal with local models, newest llama (26 Dec) | `swarm/local-pi` 4c1ba6351: works in Chrome, not ready to merge, `work/swarm/handover/03-last.md` |
| Pi alone, without a window manager; programs without cher (26 Dec) | in, 9db26c584; its images not yet played |
| Pi Desktop off the landing (26 Dec) | in |
| Donna's logo (25, 26 Dec) | a plain one since 26 Dec; the owner has not said whether it will do |
| Ladybird begins at ladybird.org, no slopshare.dev (26 Dec) | in, shown |
| NetSurf the same, low priority | cher's part in; the built-in page open |
| cher: hjkl, names in the bar, no ImGui, Ladybird from the start (26 Dec) | in, f8fbf5a6c, shown in Chrome 23:04: Ladybird's window within 2.8 s |
| w-winter's pi-roam out; Pi Durable explains itself (26 Dec) | extension out; Pi Durable has no tile; the real one is 20261226-225500-port-pi-roam |
| Five npm tools; the name `dolly-build` (26 Dec) | tools in the packer; the name waits for the owner's login |
| Paper desk on a real model, at most $1 (26 Dec) | **open**, not begun |
| Security findings on branches with tasks (24 Dec) | in the changelog, both |

### Missed until now

1. `bell`, `creature`, `draw-me`, `windfield`, `lantern`, `sleepers`, `furor`, `babel`, `gong` and `bench` are off the site's list and the landing but still in the branch. The
   owner, 26 Dec: "Drop the other ones from the landing page and this release"; 25 Dec: old demos out "to save space and iteration time". Each stays on a branch
   and leaves `round/unlock`, once nothing else uses its files. The deep hedger stays local: on its branch, not in the release.
2. `jumping-jack-build`, `snow-globe-build` and `sweep-build` are still published packages of dropped demos. They go when the house no longer needs them; `agents-repo` stays, Neovim in the house shows it.

## 2. The branches (23:08)

3,622 commits of 489 branches since 22 December are not in `round/unlock`. By patch or subject 489 of them are in all the same. The others' added lines were looked up in the
release's files (`work/swarm/scratch-00/content-in.py`, `left-content.txt`): most belong to demos the owner left out or dropped, are trials, or came in rewritten. What
belongs to shared programs and the core, and is not in:

| Branch | What | Decision |
|---|---|---|
| `fix/ladybird-dialogs` | two tabs' questions no longer take each other's place, a prompt keeps its first key, no crash on a cut default; the change log lists the first as known | **missed; in this release.** Merged on `release/missed`; rebuilds ladybird-whitney (5 min) and what installs it |
| `swarm/company-craft-question-size` | GridCraft, WordCraft and DeckCraft ask before a save that would lose something; GridCraft keeps more | **missed; in this release.** Merged on `release/missed`; about 2 hours of building, four programs side by side |
| `swarm/company-licences` | the licence texts of linked libraries, in 35 images | planned for the core round of 24 December (package-round.md, n) and **forgotten in it**; 30 recipes conflict, GTK's and Ladybird's among them. Next version, first in its package round, unless the owner wants it now |
| `swarm/company-retry-line`, `next/pi-gpui-panel` | Pi GPUI: a lost connection as one line, a side panel over the chat in a narrow window | next version: both conflict in the patch that was reworked on 26 December |
| `swarm/company-janis-web`, `company-clients` | Janis: http, FormData, Request, Node's streams | next version. The release's texts do not promise it |
| `swarm/company-mcp`, `workspace-next-mcp` | MCP in a company's workspace | not wanted: "I don't care about MCP" (the owner, 24 December) |
| `swarm/agent-toolbelt`, `tool-*` | more commands for agents, one package of them | next version; the owner asked for tools that compile well (24 December), about 20 are ready |
| `swarm/sdl-scale`, `cher-keys-scale`, `imgui-scale`, `without-x` | programs at a dense screen's scale; programs without X | next version |
| `next/stalled-file-on-unlock` | a download that stops says so and is asked for again, on every page | next version; conflicts in the page's start |
| `round/next-core`, `next/records-stand`, `round/process-groups` and the other `next/*` | the next core round | next version, as planned |
| `swarm/web-ladybird-next-safe`, `web-reader` | Ladybird's reading view and an assistant | next version |

