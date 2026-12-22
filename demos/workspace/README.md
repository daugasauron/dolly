# Workspace

A coding agent for people who do not live in a terminal: [cher](../cher/README.md) opens with the
agent's window ([Pi GPUI](../pi-gpui/README.md)) and nothing else. The agent finds a program among amy's packages, installs it and
opens it beside itself, in a window the person sees and uses.

## Images

- `workspace`: a coding agent in a window, which opens the programs a job needs beside it.
- `workspace-session`: the workspace's agent tools, skill and start script, for a recipe of your own.

## Using it

- Sign in: the model's name under the message field; `pi auth login` does the same in a terminal.
- Ask for the result, not for the program: "show me the prices in a spreadsheet". What it opens takes the
  right half; the bar's tabs show one window alone; its close button gives the conversation the screen back.
- A program's window is yours too: click and type in it, and save there before the agent changes its file.
- Ctrl+Shift+S saves the session in this browser: the conversation, the files, the installed programs. The page asks
  before it closes. A message not yet sent is not kept, nor is anything after the last save.
- A file leaves with "download it" and comes in with "upload" (the agent runs `download` and `upload`), work
  on a repository with `git push`.
- A repository brought in with its `.git` from Linux or macOS (an archive, an upload) shows every file as changed,
  100644 to 100755: Dolly keeps no permission bits. `git config core.filemode false` in it mends that; one cloned
  or made here has it already.
- On a phone each window is a tab of its own. GridCraft, WordCraft, DeckCraft and PhotoCraft need a browser with
  WebGPU; without it the agent shows a copy to read.

## For a company

[`demos/personas/workspace`](../personas/README.md) is one built from npm packages: a recipe of a page that
installs `workspace-session` and says which model, Git, wiki and tracker the tab may reach, and what the agent
is told. What that protects, and what not, is there.

## How it works

- `workspace` (the script) runs the bar and the agent's window, and starts that again when it is closed.
- [`programs.js`](programs.js) gives Pi `find_program`, `install_program`, `open_program`, `windows`,
  `look_at_window` and `use_window`, thin calls of `amy` and of `cherctl` ([cher-apps](../cher/README.md));
  [`skills/programs`](skills/programs/SKILL.md) says when to open and when only to answer.
- cher draws on the CPU: `look_at_window` reads a window's frame file, which a window on the GPU has not.

## Tests

With a scripted model, each `node demos/workspace/test/NAME.mjs [chromium|firefox]`:
`programs-browser` (find, install, open, look, type, close), `tour-browser` (nine programs opened beside the
agent) and `keeping-browser` (a saved session opened again). `files-browser` opens and saves real `.docx`, `.xlsx`,
`.xlsm` and `.pptx` files with the Craft programs and compares what each copy still holds; it needs the network once,
for the files.
