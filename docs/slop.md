# Slop and the commands

Slop is Dolly's shell, `/bin/slop` (`/bin/sh`): POSIX shell for scripts and
`-c` commands, as far as upstream build scripts and agents use it. One
process, no threads, never a copy of itself.

```mermaid
flowchart LR
  L["line"] --> PARSE["parse"] --> X{"what is it?"}
  X -- "builtin, function,<br/>compound, ( ), $( )" --> IN["runs inside Slop,<br/>one at a time"]
  X -- "program" --> SP["posix_spawn<br/>its own Worker"]
  SP -- "pipeline, &" --> PAR["run in parallel"]
```

```text
slop [-efnux]                         interactive on a terminal
slop [-efnux] -c 'command' [name arg…]
slop [-efnux] script [arg…]
```

## What it takes

| Asked for | Slop |
| --- | --- |
| POSIX, used by a build or an agent | supported; a gap is a defect |
| POSIX, without meaning here (`ulimit`, a compound after `&`) | refused, with the reason |
| `umask`, which builds set (Autoconf) | accepted; it keeps nothing and reads `0022` |
| POSIX, not yet needed | fails explicitly |
| Not POSIX (`[[ ]]`, arrays, `<( )`, brace expansion) | refused, by name where agents type it |

`help` lists what it lacks. Code: [`programs/slop.c`](../programs/slop.c).

## Builtins and limits

- Builtins: `: . source eval exec exit return break continue cd export readonly unset
  set shift read getopts local type command trap wait umask`; `test`, `[`,
  `echo`, `printf`, `true` and `false` run inside Slop when PATH finds them in
  `/bin`.
- `set -e -f -u -x` and `-o` with `errexit noglob nounset xtrace pipefail`;
  `read -r`; `trap` takes `EXIT HUP INT QUIT USR1 USR2 PIPE TERM`.
- Functions nest 63 deep; 32 programs run in the background at once.

## Interactive

History in `$HISTFILE`, Tab completion, Ctrl-R search, cursor keys.

## Commands

| Where | Commands |
| --- | --- |
| Dolly's own, `programs/commands/`, built by [`Dollyfile-system-build`](../Dollyfile-system-build) and [`Dollyfile-system-tools`](../Dollyfile-system-tools) | `cat cp mv ls echo printf touch pwd mkdir rm test stat file sleep env find time timeout xargs install du nproc realpath` |
| sbase, with patches (`config/sbase-*.patch`) where it left POSIX | the other POSIX file and text tools (`dd bs=1024k`, not `1M`) |
| Packages | `make` (GNU, `-jN`), `ninja` (Samurai), `cc`, `git`, `curl`, `gzip`, `less`, … |

- No permission bits: `test -x` is "a regular file or a directory".
- `tar` only extracts; `git archive` makes archives.
- `uname` says `Dolly wasm64`, never the browser.
- `--help` prints what each of Dolly's own commands supports; `man NAME` the
  page.
