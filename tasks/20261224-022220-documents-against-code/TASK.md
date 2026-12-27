# Documents that say what the code no longer does: links to headings that are gone, counts, lists and comments

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: audit,docs,parked

## State
Found by reading, 24 December 2026, at main e9130c6ac (the code is 069e5a4c0's). Not run. Nothing is changed. Each was looked up in the code. Links checked by a script over every tracked `.md` outside `tasks/`. What the documents say of the kernel's build is in
20261224-021855-kernel-change-is-not-built and 20261222-073914, and the boundary's contracts in 20261224-021843; neither is repeated.

## The finding
**docs/browser-stack.md**: "`stack-wrap` rewrites a program … Emacs and Donna use it." Neither does. Lean alone (`demos/lean/Dollyfile-lean`, `Dollyfile-lean-stage0`). Emacs asks for the
deeper entry with `dolly.process.stack` (`demos/emacs/Dollyfile-emacs:43-47`), so "Only the compiler asks for it" is false too.

**docs/browser-boundary.md**
- Size, "counted at each release", ends at v0.1.9. By its own command: v0.1.10 16,578, v0.1.11 17,339, main 17,342.
- "`runtime`, `build`, `display`, `input` and `snapshot` never switch" (:72, and docs/packages.md:60): `aretha` is `fixed` as well (`host/aretha/module.json:5`).

**docs/display.md**: the managers are said to be cher, phone-shell and solo. `demos/cher/nest.mojo` is a fourth, the one that uses `/dev/win/space`.

**docs/licences.md**
- "4 files marked LGPL-2.1-or-later because they are compiled into Wine": there are 17. The other 13 are the GTK 3 and 4 backends (`demos/gtk/gdk-dolly`, `gdk4-dolly`), named nowhere in that
  list, which claims to name every file of Dolly's that is not MIT. The one to mend first. (The 32 GPL files are right.)

**docs/kernel.md:28**: "A device leased to one process (gpu, audio)": the microphone too.

**docs/gpu.md:24** and `host/gpu/gpu.h:51`: a program that shows its frames itself is "a window on the X desktop", "SDL's x11 driver". A cher window goes the same way today.

**demos/README.md** lists each demo, and lacks fourteen: adele, aretha, cher, cyndi, enya, gtk-apps, imgui, ladybird, libc-test, mojo-terminal, qt, sendmail, tina, whitney. That is the whole display
stack, which other rows there name without a link.

**Links to headings that do not exist** (the page opens at its top):
- `docs/process-model.md`: `#host-modules-at-run-time` (host/README.md:154), `#threads-dsos-and-ffi` (host/README.md:185), `#spawn-and-wait` (demos/zsh/README.md:15; now `#spawn-exec-wait`)
- `docs/sources.md`: `#the-rust-and-go-seeds` (demos/go/README.md:24), `#the-seeds-compiler` (demos/llvm/README.md:42,61; now `#the-seed-compiler`)
- `docs/audio.md#microphone` (demos/speech/README.md:43), `docs/display.md#terminal` (demos/tmux/README.md:28; now `#the-terminal`)

**Comments that are contracts**
- `host/display/display.h:74-77`: "all commands already share one Wasm address space". Each has a private memory.
- `host/input/input.h:79`, `host/touch/dolly-touch-0.wat:64`: one lease "at a time". A descendant may take it over, four deep (`docs/display.md` is right).
- `demos/tina/tina/__init__.mojo`: "Its compute kernels come later."

**AGENTS.md**: nothing else false was found beyond the quota rows of 20261224-021843. The core depends on no demo in code: only comments and tooling name one.

Checked and true: the limits table of process-model.md, the module table of host/README.md, slop.md's builtins, options and limits, the frame limit, abi/README.md's table and image files as far as read.

## Ways to reconcile
1. Recommended: one commit for the `.md` files; no image but `dolly-docs` is rebuilt. Delete the Size table instead of filling it: nobody kept it for two releases, and the command says
   it. The comments in `display.h`, `input.h` and the touch WAT change digests that programs are built against, so they wait for the next core round.
2. A link check of headings in `npm run test:source` (twenty lines, as `work/swarm/audit/scratch-A5/anchors.py`). Eight dead links in the life of one rewrite: worth it only if the check is that small.

## Done when
The rows above are mended, and the script finds no dead heading.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
