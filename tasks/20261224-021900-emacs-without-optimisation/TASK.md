# Emacs is built without optimisation for a reason Dolly can now remove

- STATUS: CLOSED
- PRIORITY: 80
- TAGS: audit,performance,parked

## State
Found by reading, 24 December 2026, at main 069e5a4c0 (the same on round/0.1.12). Not run. Nothing is changed.

## The finding
Both Emacs packages are compiled with `-O0` (`demos/emacs/Dollyfile-emacs:29-41`, `demos/gtk-apps/Dollyfile-emacs-gtk:44-54`): its garbage collector looks for pointers on the stack, WebAssembly's locals are not there, and an `-O2` build crashed. For the same reason it asks for the deep stack (`Dollyfile-emacs:43-46`).

On 24 November Ladybird, whose collector has the same need, got the answer: Binaryen's `--spill-pointers`, made to work on wasm64 in the `binaryen` package (3bcd0ca1f; `demos/tools/README.md:27`). It writes each pointer to the stack before a call. Measured there: about 10 % slower than an unsafe
optimised build, and right (tasks/20261123-224919-ladybird, lines 101-120). Emacs, older (30 September), was not revisited.

That Emacs gains is a guess, though a likely one: `-O0` code reads and writes memory for every variable. Its compile of the Lisp sources is most of the package's build time, and would gain too.

## Ways to reconcile
1. Recommended: build at `-O2` and pass `temacs` and `emacs` through `wasm-opt --spill-pointers`; drop the deep stack if the first prompt then fits. The dump must come from the program after the pass. Rebuilds two packages.
2. Leave it, and name the pass in the comment as the way out.

## Done when
`emacs --batch` byte-compiling a large file is measured before and after, and the recipe's collector check passes at `-O2`; if it is not faster, this is closed with the numbers.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
