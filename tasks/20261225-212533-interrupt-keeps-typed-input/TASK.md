# Ctrl+C keeps what was typed before it (R4, 25 December 2026, for next-core's kernel; not this round)

- STATUS: OPEN
- PRIORITY: 90
- TAGS: kernel,tty

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

While a program runs in front of the interactive shell, keys nobody reads wait in the terminal. On Linux the interrupt
character throws them away (termios, no NOFLSH). Dolly's kernel does so in a program's own terminal
(kernel/pty.c, line 256), but not at its console: `dolly_kernel_interrupt_tree` signals the shell's programs, and
`dolly_kernel_terminal_discard` runs only when the process that owns the terminal ends, which the shell does not.

Seen: `sleep 100`, Escape, Ctrl+C, then `true` typed at the prompt: the shell reads Escape and `t` as one key and says that
`rue` is not found. 12 of 12 in Chrome, also with half a second between the two keys (work/swarm/scratch-R4/esc.mjs,
round/unlock 1d91c1dea). With a plain letter in place of Escape the letter would stand before the next command.

To mend: the console's interrupt discards the waiting input unless the mode has NOFLSH. The kernel's change rebuilds every
image, so it goes with next-core. test/html-browser.mjs presses Backspace after Escape until then; take it out with the mend.
Task: tasks/20261225-212540-interrupt-discards-typed-input on round/unlock.
