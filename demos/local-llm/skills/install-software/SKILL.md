---
name: install-software
description: Install a program that is missing here, such as Python, Lua, SQLite, tar or a library. Read it when a command is not found.
---

`amy` is this machine's package manager. `apt`, `pip` and `npm` do not exist.

```sh
amy list | grep -i python
amy install python
```

- `amy list` prints every package, one a line with what it is. Look there first and use the exact name.
- A command works at once after its package is installed.
- If `amy install NAME` says it needs a host module, such as `dso@0`: `nena enable dso`, then install again.
- If no package fits, say so, and solve the task with the installed commands, in C, or in JavaScript with `janis FILE.js`.
