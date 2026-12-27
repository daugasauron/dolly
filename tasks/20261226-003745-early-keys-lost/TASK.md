# A command typed as soon as the start image is ready is lost

- STATUS: OPEN
- PRIORITY: 130
- TAGS: kernel,terminal,keys

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

Found 26 December by agent 08, looking for why the dropped files' test stood still in its second frame.

**Measured** (scratch-08/early.mjs, `echo EA$((1+1))RLY` and Enter typed as soon as the page says "ready", then 5 s,
8 starts of each image in each browser, on the site copy 9449, PC under load):

| Image | Chrome | Firefox |
|---|---|---|
| `default` | 0 of 8 kept | 0 of 8 kept; twice the end of the line came through, `((1+1))RLY`, and ran as a wrong command |
| `system` | 8 of 8 kept | 8 of 8 kept |

**Cause, read in the code, not yet proven by a changed image:** `default` starts `/etc/dolly/init.slop`, which runs
`/bin/foreground /bin/slop -e "$HOME/.dollyrc"` (the greeting) before the shell. When a process that owns the terminal
exits, `mark_process_exited` (kernel/process-kernel.c:612) discards what is unread: "typed for it". What a person types
during the greeting is thrown away with it. `system` starts its shell directly and has no such child.

**Who meets it:** a person who types at once, on the image the front page calls Terminal, and a program or test that sends
a command at "ready": it waits for ever for a result (`__dolly.submit`).

**Not covered by next/solo-early-keys:** that is solo's window manager before its first window; this is the shell on Dolly's console.

**Ways** (both change images, so for a core or image batch, not for this version):
1. The kernel discards only when the owner ended by a signal (Ctrl+C on a program that reads); after an ordinary exit
   type-ahead stays, as on Linux. General, but a seed change; what the discard was made for has to be looked up first.
2. `init.slop` runs `.dollyrc` without `/bin/foreground`. Only `default` changes, but a `.dollyrc` that asks something
   or is to be interrupted then has no terminal.

I would take 1. Test: early.mjs's step in test/ for `default`, in both browsers.
