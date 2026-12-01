# Modules that grant no browser authority (sockets, pty, dso, console): modules or facts of runtime@0

- STATUS: OPEN
- PRIORITY: 200
- TAGS: audit,architecture,host-modules

From the audit of 2026-12-01 (`work/audit-1201/REPORT.md`, host modules).

## What it is

Five of the 22 host modules give a program nothing of the browser: `sockets@0` (AF_UNIX only,
`host/sockets/client.c:51,79`; it cannot reach the network), `pty@0`, `dso@0`, `stack@0` and
`console@0`. They are kernel or libc facilities that a recipe opts into with `REQUIRES HOST`.
Measured over the 307 recipes: sockets is declared by 100, dso by 61, pty by 5, stack by 3,
console by none (it is the embedding's API for a program's standard streams).

The owner on 2026-11-25, about the time zone: "The normal clock is baked into the runtime right?
I want to do the same for time zone", done in v0.1.9 (`376d727db`, `timezone@0` went into
`runtime@0`). By the same measure, a local socket and a pseudo-terminal are POSIX facts of the
environment, not capabilities.

## Why each is a module

- sockets: the owner's decision of 2026-10-08 to restrict network things; at the time the
  question was whether sockets meant the network. AF_UNIX-only settles that they do not.
- pty: only terminals and multiplexers need it (tmux, the Ghostty apps); it moved into the
  kernel in v0.1.6.
- dso: dynamic loading changes how an executable is linked and what the supervisor loads.
- stack: it gates JSPI in the process Worker, a browser feature; this one has a reason of the
  boundary kind to stay apart.
- console: an embedding chooses a terminal or three pipes.

## The question

Which of sockets, pty and dso are basic facts every image has (in `runtime@0`, no
`REQUIRES HOST` row in 100 recipes), and which stay opt-in because they cost link time, seed
size or kernel memory? A module that a third of the catalog declares and that grants nothing is
close to a fact.

## What would settle it

Per module: the kernel bytes and the seed/libc change of making it unconditional (measure the
kernel Wasm with and without), and the owner's choice. The audit measured only the declarations.

## State, 2 December 2026: decided

The owner agreed ("sounds good") to move `sockets@0` and `pty@0` into `runtime@0`, as the time
zone was: neither grants a program anything of the browser. `dso@0` stays a module (it changes
how a program is linked and loaded), `stack@0` and `threads@0` too (browser resources: JSPI,
Workers). The recipes lose their `REQUIRES HOST sockets@0` and `pty@0` rows. It changes the
process-side contracts, so it goes into the next seed round.
