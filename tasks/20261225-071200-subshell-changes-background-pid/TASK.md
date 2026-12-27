# In Slop a program started with & inside ( ) changes the outer shell's $!

- STATUS: OPEN
- PRIORITY: 120
- TAGS: commands,bug

Seen in Chrome on 25 December 2026, in Slop's own session, by a line of `test/process-browser.mjs`:

    sleep 100 &
    (cat /dev/zero | sleep 5 & wait)
    kill $!          # kill 106: No such process; `wait $!`: not a background program of this shell

`$!` names the subshell's program afterwards. In dash and bash it is still `sleep 100`'s. The outer `sleep 100` runs on, and a script
that stops its server with `kill $!` after such a line does not stop it. Not looked at: whether `$?`-like state or the list of
background programs leaks the same way (`last_background` and `background_programs` in `programs/slop.c`).

Slop is in the seed, so the mend waits for the next core batch. Done when the three lines above end `sleep 100`, as a case of
`test/cases/shell.json`.
