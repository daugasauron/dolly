# Slop drops the single quotes in `"${x:-'none'}"`, where every other shell keeps them

- STATUS: CLOSED
- PRIORITY: 180
- TAGS: audit,slop,shell,compatibility,bug,parked

## State
Proven by running, 24 December 2026, at main e65e5edec: `slop.c` unchanged, compiled for this PC, beside dash, `bash --posix` and Bash, which
agree with each other (`work/swarm/audit/scratch-A3/native/last.sh`). Not run in Dolly. The round branch does not touch the file.

## The finding

| Script, `name` unset | dash and Bash | Slop |
|---|---|---|
| `v="${name:-'none'}"; echo "$v"` | `'none'` | `none` |
| a here-document with `${name:-'none'}` | `'none'` | `none` |

Status 0, no message, another text. Inside double quotes, and in a here-document, a single quote is an ordinary character, in the word
after `:-`, `-`, `:=` and `:+` too. `expand_parameter_word` (`programs/slop.c:964`) begins that word with `quote = '\0'`, as if it stood
outside quotes, so `'` opens a quoted part and is taken away (line 980). It knows better at hand: `expanding_protection == 'q'` says that
the whole stands in double quotes, and line 996 asks for it. In the pattern of `${x%word}` single quotes do quote, also inside double
quotes, and Slop is right there.

Where it is used: SQL and JSON written by scripts, `"WHERE name = ${NAME:-'unknown'}"`, and messages. A literal default of this form
is in none of the repository's own recipes and scripts, so the ports do not show it.

A second difference with the same root, the reading of an inner text by the rules of an outer one: in a here-document a command in backquotes does
not lose its layer of backslashes. `` `echo \$x` `` gives `$x` where the others give the value of `x`; `expand_heredoc` does not call
`defer_backtick`, which does it for ordinary words. In `$(( ))` backquotes are refused as "invalid arithmetic expression".

## Ways to reconcile
Recommended: in `expand_parameter_word` a `'` is ordinary when the word stands in double quotes or in a here-document and is not a pattern:
one condition on line 980. The here-document's backquotes go through `defer_backtick`, and so do arithmetic's. All of it is Slop, so every image; next
core round.

## Done when
The two lines of the table print `'none'`, `"${x%'*'}"` still takes a literal star, and `cases-sh.txt`'s "exp nested quotes in
default", "heredoc expansion quotes", "heredoc backtick" and "arithmetic nested" agree with dash or Bash.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
