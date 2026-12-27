# `sort` ignores options given after its key

- STATUS: CLOSED
- PRIORITY: 100
- TAGS: core,commands,0.1.12

- `sort -t'|' -k3 -nr` gives a wrong order and no error in 0.1.11; `sort -t'|' -nr -k3` is right. Found by swarm agent 08
  while it rehearsed the company gateway's video: agents and people write it both ways.
- Cause, as the agent read it in sbase's `sort.c`: `-k` takes the options given before it
  (`addkeydef(EARGF(usage()), global_flags)`); POSIX applies them to every key that has none of its own.
- Fix: give such keys the options after all of them are read, a few lines. `sort` is in the base, so this rebuilds every
  image: it goes with the next core batch.
- Done when a test in a real browser gives the same order for both spellings, and a key with its own options keeps them.

## The commands an assistant types, against GNU's (agent 09, 23 December)

325 forms of grep, sort, sed, cut, tail, head, wc, od, find and xargs, run natively with GNU's in the POSIX locale. Mended on `swarm/core-batch`, one
commit a command, each with a step in `test/cases/shell.json` that fails without it:

- sort: options after `-k`; a key with options of its own takes none of the global ones; `-n` reads no exponent.
- grep: `-c` names the file; `-n` no longer replaces `-c`, `-l` or `-q`; standard input's name.
- tail: a file's name came after its lines when the output was no terminal. head: `-c`.
- sed: `\t` and `\r` in patterns, brackets, `y` and replacements, as GNU's (a `t` in brackets before, by Dolly's regex a tab elsewhere); `s///i` did nothing; a one-line `a`, `i` or `c` kept the blank before its text.
- od: `0a` was written `a`, so `od -An -tx1 | tr -d ' \n'` gave a wrong hash; `-c`; words of two bytes by default; the sign of `-t d`.
- find: `-iname`, `-xdev`, `-exec` without `{}`. xargs `-I`: a line's leading blanks.

Left as they are:

- grep: `[\t]` is a backslash or a t, as in GNU's; `\t` outside brackets is a tab in Dolly's regex, where GNU's takes a t and warns.
- An error today, so an assistant sees it: options after the operands (`sort p -r`); grep `-o -r -A -B -C -m`; sort `-s -V -h -z`, long options; head
  `-n -N`, `-q`; tail `+N`, `-q`; sed `1~5`, `1,+2`, `/re/I`, `-s`; find `-printf -regex -mmin -ls -execdir -links`; xargs `-d -a -i`.
  toybox's grep and sed have most of theirs.
- **Silent, still wrong:** sed takes `\U&` as `U`, `\t` in the text of `a`, `i` or `c` as `t`, and `0,/re/`; it adds the last line's missing newline. `sort -m` of unsorted
  files, where POSIX promises nothing.

**In Dolly** (24 December, one run each): the shell cases pass in Chrome and Firefox with these commands and fail with the old ones.
A review (agent 05) then found that `s/a/b/ # comment` had become an error; mended with a case, and `s//x/I` and `od -t x9` are refused as in GNU's.
That last change has only been run natively: 287 of the forms compared then give GNU's output, as before it.

Closed, 27 December 2026. In the release: e5163c3bf.
