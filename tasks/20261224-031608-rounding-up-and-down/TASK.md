# Numbers can only be rounded to the nearest

- STATUS: CLOSED
- PRIORITY: 60
- TAGS: libc,ports,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** A program that must never claim too much reckons in intervals: the lower end of every sum rounded down, the upper end up, so the true value lies between them. In C it asks the processor for that with `fesetround(FE_UPWARD)`. Z3, the solver behind the school timetable, does so in one of its parts, and that file does not compile for Dolly: the names aren't declared.

**Measured.** `npm run image -- z3` on 24 December stopped in one file of Z3 4.15.4, `src/util/hwf.cpp`: `FE_UPWARD`, `FE_DOWNWARD` and `FE_TOWARDZERO` are undeclared. In the demo each such request now ends that one method with an error that says so. It costs neither speed nor exactness elsewhere: Z3's other arithmetic is by whole numbers and fractions of any length, and the timetable doesn't use the part in question. Nothing was measured of how much slower a way round would be.

**Where.** WebAssembly itself: its arithmetic rounds to the nearest, ties to even, and has no instruction to change that (WebAssembly Core Specification, "Floating-Point Operations", rounding). `libc/musl/arch/dolly/bits/fenv.h` says so and rightly names only `FE_TONEAREST`: a program finds out when it is compiled, not by a wrong result.

**What it would unlock** (a guess, none tried). Programs that keep bounds by the processor's rounding: CGAL's fast exact geometry, Boost.Interval, and solvers that prove with machine numbers.

**Ways to do it**
1. Leave it, and patch the program in its own package. Right for one that uses it in a corner, like Z3.
2. A small header for such packages that gives the sum, product, quotient and root rounded up or down in software: reckon to the nearest, find the error exactly (`fma`, or Dekker's and Knuth's sums), and step to the neighbouring number where needed. A few operations instead of one. No contract, no seed; every program must call it by name, so it doesn't help code that sets the mode and then uses plain `+`.
3. An instruction of WebAssembly's own. Not ours to make.

**How to know it's done.** For the second way: a million random pairs give the same bits as `fesetround` on the PC, and CGAL's own tests of its interval type pass.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
