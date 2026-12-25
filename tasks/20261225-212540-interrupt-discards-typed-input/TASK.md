# Ctrl+C at the console discards what was typed before it

- STATUS: OPEN
- PRIORITY: 200
- TAGS: kernel,terminal,next-core

While a program runs in front of the interactive shell, keys nobody reads wait in the terminal. On Linux the interrupt
character throws them away (termios, no NOFLSH). Dolly's kernel does so in a program's own terminal
(kernel/pty.c, line 256), but not at its console: `dolly_kernel_interrupt_tree` signals the shell's programs, and
`dolly_kernel_terminal_discard` runs only when the process that owns the terminal ends, which the shell does not.

Seen: `sleep 100`, Escape, Ctrl+C, then `true` typed at the prompt: the shell reads Escape and `t` as one key and says that
`rue` is not found. 12 of 12 in Chrome, also with half a second between the two keys (work/swarm/scratch-R4/esc.mjs,
round/unlock 1d91c1dea). With a plain letter in place of Escape the letter would stand before the next command.

To mend: the console's interrupt discards the waiting input unless the mode has NOFLSH. The kernel's change rebuilds every
image, so it goes with next-core. test/html-browser.mjs presses Backspace after Escape until then; take it out with the mend.

## Done when

- `sleep 100`, a letter, Ctrl+C, then a command typed at the prompt: the command runs as typed, in both browsers. With NOFLSH set the letter stays.
- The Backspace step in test/html-browser.mjs that names this task is out, and the test is green ten times in each browser.
