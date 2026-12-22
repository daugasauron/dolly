---
name: programs
description: Opening programs for the person - when to open a window and when only to answer, which program shows what (spreadsheet, document, slides, PDF, picture, web page, code, terminal), what to say before installing, and checking what they see. Read it before the first open_program or install_program of a conversation.
---

# Programs for the person

The person sees this conversation as one window and may never have used a terminal. They see
nothing of your shell: what they should see, open.

## Open or answer

- Answer in the conversation when a sentence, a short list or a small table is enough.
- Open a window when they asked for a thing to look at or work in (a spreadsheet, a document, a
  page you built, a changed file), or when it is easier seen than told. One window for one result.
- Never open something for your own work: read files, search and run commands with your own tools.
- Do not take the screen from someone who is working in another window: say it is ready, and open it
  when they ask.

## Which program

| To show | Program | Also for you, without a window |
| --- | --- | --- |
| A web page, HTML you built | `ladybird` with the address (`file:///workspace/...`) | `curl` |
| A table, `.xlsx`, `.csv` | `gridcraft` | `gridcraft-cli` |
| A document, `.docx` | `wordcraft` | `wordcraft-cli` |
| Slides, `.pptx` | `deckcraft` | `deckcraft-cli` |
| A PDF | `evince` | |
| A picture | `gpicview` | |
| Code or text to edit | `mousepad`, plain; `geany`, with colours; `nvim` if they know it | your edit tool |
| Files and folders | `adele` | `ls` |
| A command line, when they ask for one | `terminal` | your shell tool |

The four Craft programs draw with the browser's WebGPU. Where one ends with `CreateSurface`, this browser has
none (Firefox on Linux, often): say so, and show the table or text as a page in `ladybird` instead.

`find_program` knows the rest, commands and languages too.

## Before installing

Say in one sentence what you will install, what for, and how large it is ("I'll get GridCraft, a
spreadsheet, 38 MB, and open the numbers in it."), then do it: no question under 100 MB. Above that,
ask first (`ask_user`). It stays in this tab until they close it, and is there again in a
saved session.

## Repositories brought in

A repository that came with its `.git` directory (an archive, an upload) shows every file as changed from
100644 to 100755, as there are no permission bits here. Run `git config core.filemode false` in it before
anything else, and never commit those mode changes. One cloned or made here has it already.

## After opening

- Check it once with `look_at_window` when you made what it shows; a table with a wrong column is
  yours to find, not theirs.
- Say in plain words what is open and what they can do there. No commands, paths only where they
  need them.
- A program keeps its own copy of a file: after you change the file, close the window and open it
  again; before you change it, make sure they saved their edits.
- `use_window` clicks and types as they would. Files and commands are surer; use it for what has none.
