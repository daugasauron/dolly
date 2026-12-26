# Dolly's cc takes no -mllvm (every-byte, task 20261226-030342)

- STATUS: CLOSED
- PRIORITY: 70
- TAGS: cc,toolchain,parked

## State

Found while the demos of the next version were made, on or after 24 December 2026.

## The finding

Asked: can `-mllvm -simplifycfg-sink-common=false` keep two stores of two lines apart, for the program a visitor has just rewritten?
Measured on 2026-12-26 in Dolly (Chrome): `cc -O2 -gline-tables-only -mllvm -simplifycfg-sink-common=false tank.c` ends with status 64,
"cc: unsupported option: -mllvm". The option is in our LLVM's source (SimplifyCFG.cpp:148, on by default, used at 8906), so the pass
is the likely one, but whether switching it off is enough is not measured. MergedLoadStoreMotion joins stores too, without a switch.

For now `tank.c` holds the one array in question as `volatile`. A line of a visitor's own can still lose its line this way.
Small and general, if the driver is touched anyway: `cc` hands `-mllvm X` to clang as it stands.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
