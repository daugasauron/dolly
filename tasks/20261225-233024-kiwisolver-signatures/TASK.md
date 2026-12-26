# Matplotlib's constrained_layout ends Python

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: python,matplotlib,packages,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

Seen 25 December, cyndi-sales in Chrome (tree-04p): a figure with `figure.constrained_layout.use` ends the interpreter:
`RuntimeError: function signature mismatch at python.method_vectorcall_NOARGS`.

Cause, read in the source of kiwisolver 1.5.1 (py/src/solver.cpp, constraint.cpp, expression.cpp, term.cpp, variable.cpp): its
`METH_NOARGS` functions take `self` alone, for example `Solver_updateVariables( Solver* self )`, cast to `PyCFunction`, which
CPython calls with two arguments. Wasm checks the type of an indirect call.

Hits: any figure with `layout="constrained"` or `constrained_layout=True`, in every image with demos/python's kiwisolver.
Mend, not made: a second, unnamed `PyObject*` parameter in those functions (a patch in Dollyfile-kiwisolver), or the
compiler's cast emulation for that package. Rebuilds kiwisolver, matplotlib and what installs them.
cyndi goes round it since `swarm/cyndi-look`: `figure.autolayout`.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
