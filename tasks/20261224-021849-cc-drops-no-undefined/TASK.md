# `cc -shared -Wl,--no-undefined` succeeds with undefined symbols

- STATUS: CLOSED
- PRIORITY: 140
- TAGS: audit,compiler,dso,compatibility,parked

## State
Proven in Dolly, 24 December 2026 (`work/swarm/audit/scratch-A3/dolly-run.mjs`, result `dolly-run.log`): `cc -shared -fPIC -Wl,--no-undefined u.c -o u.so`,
where `u.c` calls a function that nothing defines, ends with status 0 and writes the library, without a word. `-Wl,-z,defs`, the other spelling of the same wish,
says "unknown -z value: defs" and also ends with 0. The round branch does not touch it.

## The finding
`add_linker_arguments` (`programs/compiler.cpp:330-337`) drops `--no-undefined`, `--as-needed`, `--no-as-needed`,
`--allow-shlib-undefined` and `--version-script` without a word. Its comment gives the reason: "Dolly links no
ELF shared libraries, so these policies have no meaning; the typed import validation after linking decides."

Dolly has shared libraries since `dso@0`, and for them the validation does not decide.
`link_process_shared_object` links with `--unresolved-symbols=import-dynamic`, and
`validate_process_shared_object` accepts any function or tag imported from `env`, and any symbol of `GOT.mem`
and `GOT.func`, whatever its name (lines 1733-1743). A misspelt function therefore links, the library is
installed and packed, and the first to know is `dlopen` in a session. `--no-undefined` is how upstream builds ask for
exactly this check: Meson passes it by default (`b_lundef`), and so do many libtool and CMake projects. A driver
that reports success for a check it did not make is what the porting rules forbid.

Part of it is right: libc's symbols come from the program that loads the library, so a plain `--no-undefined`
handed to wasm-ld would refuse every library. Dolly knows those names, though: `/usr/lib/dolly/process/libc.symbols`
lists them, and the `-l` libraries on the line name the rest.

`--version-script` also hides symbols on ELF (`local: *;`). Dropped, everything is exported. That makes a library
larger and lets two of them clash; it breaks no link. Say it in the driver's help.

## Ways to reconcile
Recommended: keep `--no-undefined` as a flag of the driver. After the link of a shared library, compare its `env`
and `GOT` imports with `libc.symbols`, `rdynamic.exports` and the exports of the libraries on the line, and fail
naming the ones left. `validate_process_shared_object` already walks the imports. It is the seed's compiler, so
every image, and in force a round later. Expect a few ports to fail truly; build Meson's shared ones first.

Others: a warning in place of the failure; or refuse the option by name, which would break Meson's default.

## Done when
A library that calls `no_such_function` fails to link with `-Wl,--no-undefined` and links without it.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
