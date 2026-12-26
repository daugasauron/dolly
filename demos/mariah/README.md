# mariah

A text editor in a window of its own: [gpui-component](https://github.com/longbridge/gpui-component)'s editor with
[tree-sitter](https://tree-sitter.github.io)'s colours, on GPUI's platform for whitney ([`demos/gpui`](../gpui/README.md)), built inside
Dolly by Cargo.

## Images

- `mariah`: a text editor with tabs, a file tree, search and colours.
- `editor`: mariah alone on its page, its own source open in it.
- `mariah-crates-1`: a build stage: part 1 of 8 of the crates it needs.
- `mariah-crates-2`: a build stage: part 2 of 8 of the crates it needs.
- `mariah-crates-3`: a build stage: part 3 of 8 of the crates it needs.
- `mariah-crates-4`: a build stage: part 4 of 8 of the crates it needs.
- `mariah-crates-5`: a build stage: part 5 of 8 of the crates it needs.
- `mariah-crates-6`: a build stage: part 6 of 8 of the crates it needs.
- `mariah-crates-7`: a build stage: part 7 of 8 of the crates it needs.
- `mariah-crates`: a build stage: every crate it needs, compiled, its tree kept.

`amy install mariah` in a session of `cher`; `mariah [FOLDER] [+LINE] [FILE[:LINE]]...` or the launcher opens it. It ends when its window is
closed, so `EDITOR=mariah` serves Git and others.

## How it works

- [`commands.rs`](src/commands.rs) names every command once: the bar, the keys, the hints after Control+K and the list of all commands
  are made of its table.
- [`document.rs`](src/document.rs) is an open file, [`files.rs`](src/files.rs) the folder's tree, [`picker.rs`](src/picker.rs) the one
  line with a list below it that opens, saves, searches and goes to places, [`workspace.rs`](src/workspace.rs) the window.
- [`languages.rs`](src/languages.rs) has the languages; Mojo's colours and a Dollyfile's are [ours](src/queries), a Dollyfile being
  read by the shell's grammar.
- [`config/gpui-component.patch`](config/gpui-component.patch) is what Dolly changes in the editor: what a program may ask of it, and
  its faults. [`prepare-mariah-sources.py`](prepare-mariah-sources.py) stages the sources.

## Limits

- One cursor, no language servers, no folding. UTF-8 only: another file is refused, not changed.
- A file above 4 MiB is shown without colours.
