# Sessions and files in and out

A session is a save of a tab's whole filesystem in this browser. It keeps
files, not processes. `upload` and `download` move one file at a time between
your computer and the session.

```mermaid
flowchart LR
  K["kernel: every path, streamed"] -- "snapshot@0" --> G["page: gzip"] --> I[("IndexedDB")]
  I -- "/session/?name=NAME" --> R["empty filesystem<br/>← the save<br/>→ ENTRY"]
```

| | |
| --- | --- |
| Save | `Ctrl+Shift+S`; a name of `A-Z a-z 0-9 . _ -` |
| Open | `/session/?name=NAME`, or `/sessions/` to list, rename, export, import |
| Holds | Every file, directory, link and its time; installed packages |
| Leaves out | `/dev`, `/proc`, `/run`, processes, scrollback, the shell's state |
| Size | 16 GiB, 1,000,000 paths |
| Recover | `session-recover` copies a saved session's files to a directory |
| Version | A save belongs to the version that made it: `/v0.1.9/sessions/` lists 0.1.9's, a later version's pages do not |

| Command | |
| --- | --- |
| `upload PATH` | The browser's file picker; into a new file, or into a directory under the file's own name |
| `download FILE` | Offers the file; nothing is saved until you click Save |

| Part | Code |
| --- | --- |
| Save and restore | [`host/snapshot/`](../host/snapshot/module.json), [`kernel/system-snapshot.c`](../kernel/system-snapshot.c) |
| The site's list | [`site/sessions.mjs`](../site/sessions.mjs) |
| Upload, download | [`host/upload/`](../host/upload/module.json), [`host/download/`](../host/download/module.json) |

Uploaded bytes are ordinary sandbox data: allowed HTTP can send them on.
