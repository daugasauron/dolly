# Python's decimal module is the slow one, for a compiler limit of September that looks gone

- STATUS: CLOSED
- PRIORITY: 110
- TAGS: audit,performance,cleanup,parked

## State
Found by reading, 24 December 2026, at main 069e5a4c0 (the same on round/0.1.12). Not run. Nothing is changed.

## The finding
Python is built without `_decimal`, the C part of `decimal` (`demos/python/cpython-Setup.local:23-27`): "its portable libmpdec path is a pathological cold compile in the embedded compiler". The line is of 3 September (c4dbe3ad0). The portable path is taken because `demos/python/config.site-dolly:10-14` denies the type `__uint128_t`:
the compiler "cannot yet link compiler-rt's multiplication and division helpers".

Those helpers are now in every program's library: `libc/prepare.sh:90-100` compiles the whole list of compiler-rt's CMake file, `multi3.c`, `udivti3.c` and `umodti3.c` in it, and Slopyard's `-U__SIZEOF_INT128__`, there for the same limit, was taken out in task 20261102-133232-recipes-apps.
So the first reason is gone by the code. Whether the compile is still very slow, with the 128-bit path or without, nobody has looked since; the compiler has been replaced several times.

What it costs: money sums, pandas and openpyxl on `Decimal`, and DuckDB results in Python run upstream's version of `decimal` written in Python, which is known to be many times slower (not measured here).

(Task 20261224-021943-python-configured-for-the-old-libc covers the first answer alone and expects `test_decimal` to gain; it cannot while `_decimal` is left out. Do both together.)

## Ways to reconcile
1. Recommended: take out the `__uint128_t` answer and the `_decimal` line, build, and note the seconds that `libmpdec` takes. Rebuilds Python and what stands on it; no core.
2. If the compile is still too slow: `-O1` or `-O0` for that one file, as the recipe already does for others (`demos/python/Dollyfile-python:80-172`), and look at those again too.

## Done when
`python -c "import _decimal"` works and a loop of 100,000 divisions is timed before and after, or this is closed with the compile time that forbids it.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
