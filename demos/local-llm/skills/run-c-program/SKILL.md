---
name: run-c-program
description: Write, compile and run a program in C or C++ on this machine. Read it when a C program does not compile or run, or before a program of more than one file.
---

One file: write it with the `write` tool, then compile and run it in one command.

```sh
cc -O2 -o /workspace/primes /workspace/primes.c -lm && /workspace/primes
```

- Include a header for every function: `<stdio.h>`, `<stdlib.h>`, `<string.h>`, `<math.h>`, `<stdbool.h>`.
- An error names the file and the line. Read that line, change it with `edit`, compile again.
- The program gets no keyboard: put its input in the source or in a file, never `scanf`.
- Several files: `cc -c a.c && cc -c b.c && cc -o app a.o b.o`, or a `Makefile` and `make`.
- C++: `c++ -O2 -o app app.cpp && ./app`.
- `fork` and native x86 code do not exist here.
