# Desktop: a second Ghostty's shell fails with /bin/slop: Resource busy

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: bug,desktop,owner,0.1.9

The owner (2026-11-25): "I can't start 2 ghostty shells. The second one gives an error like:
/bin/slop: Resource busy."

Cause (read, 2026-11-25): Ghostty's command is `~/.config/ghostty/welcome.slop`
(`demos/desktop/Dollyfile-desktop`), whose last line was `/bin/foreground -i /bin/slop`. A foreground
spawn claims the page's own terminal, and the kernel gives it to one tree at a time
(`kernel/process-kernel.c`, `EBUSY` when the spawner does not descend from the foreground). The
first terminal's shell held it, so the second was refused. A shell in Ghostty has a pty of its
own and needs no foreground: the line is now `exec /bin/slop`. Ctrl+C in Ghostty reaches the
pty's holders (`kernel/pty.c`), so it is unchanged. Branch `fix/desktop-terminals` (`work/desktop-fix`).

## Done when

The desktop test opens a second Ghostty beside the first and its own shell runs a command, in
Chromium and Firefox.

## Closed (2026-11-25)

`42f4fceab` on `fix/desktop-terminals`, merged into main: `welcome.slop` ends with `exec /bin/slop`. `demos/desktop/test/desktop-browser.mjs` opens a second Ghostty beside the first, whose own shell (without the first's variable) colours cells; it passed in Chromium and Firefox (90 s each) on the round's catalog with the desktop image rebuilt (`work/integrate-018`).
