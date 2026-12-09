# Packages and amy

A package is a `PACKAGE` recipe: the unit of reuse. A recipe adds one with an
`INSTALL` row; a running session adds the same row with `amy install NAME`.

```mermaid
sequenceDiagram
  participant U as amy install cmake
  participant P as packages@0 (page)
  participant E as dollyfile (engine)
  U->>P: amy-index.txt
  P-->>U: cmake RECIPE SHA256
  U->>E: may this image hold it?
  E-->>U: first cc (status 3)
  U->>P: snapshot of cc's pin
  U->>E: dollyfile install cc
  U->>P: snapshot of cmake's pin
  U->>E: dollyfile install cmake
```

- No solver: the rows are the recipe's pins. The only unpinned step is looking
  the name up in the index.
- A package whose host modules the image lacks is refused by name; where the
  session has `nena@0`, amy has nena enable them first.
- Files of an installed package: `/etc/dolly/files/NAME`. `amy remove NAME`
  takes a session's package away again.

| Command | |
| --- | --- |
| `amy list` | Every package, whether it is installed, one line each |
| `amy info NAME` | Its `INSTALL` row |
| `amy install NAME` | It and the packages it installs |
| `amy remove NAME` | A package the session installed |
| `amy which COMMAND` | The packages whose name or description names it |
| `amy env` | The installed packages' variables as `export` lines, for a shell started before the install |
| `amy applications` | Packages with a window of their own |
| `amy server [URL]` | Where packages come from: the page's image directory unless named; another needs `http@0` (`nena enable http`) |

| Part | Code |
| --- | --- |
| amy | [`programs/commands/amy.c`](../programs/commands/amy.c) |
| The engine's `install` | [`programs/dollyfile.c`](../programs/dollyfile.c) |
| The page's side: index, verified snapshots, the policy | [`host/packages/`](../host/packages/module.json) |
| The index the site publishes | [`scripts/generate-routes.mjs`](../scripts/generate-routes.mjs) |

## What makes a good package

- It holds its own build, `FROM` a toolchain; a package that only copies a
  demo's build is a shortcut.
- It installs into `/usr/bin`, `/usr/lib`, `/usr/share`; a command is in
  `/usr/bin`, a launcher if its files live elsewhere.
- Its manual page is a retained file `man NAME` prints.
- It is worth having when someone would `amy install` it, whatever else uses it.

## Switching modules: nena

`nena` lists the page's modules and their state; `nena enable gpu` and
`nena disable gpu` switch one. Only an image that declares `nena@0` and a page
that gives it can ([host modules](host-modules.md#switching-at-run-time)).
`runtime`, `build`, `display`, `input` and `snapshot` never switch.
