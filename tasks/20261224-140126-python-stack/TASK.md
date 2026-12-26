# Python does not ask for the deeper stack that Dolly has

- STATUS: CLOSED
- PRIORITY: 220
- TAGS: python,process,correctness,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** The `tests` image runs Python's own tests. `test_ordered_dict` ended there with "Maximum call stack size exceeded", status 126. The test is `test_highly_nested`: it frees 1,000 `OrderedDict`s
nested in each other, and Python holds one C call after the other for that. In a small script 1,000 still go; inside unittest, which stands on some calls already, they do not.

**The setting is there, and Python does not use it.** `docs/browser-stack.md`: a program with the section `dolly.process.stack` is entered through `WebAssembly.promising`, whose stack is 1.9 times as deep in Chrome. The compiler,
Emacs and Donna have it. `demos/python` does not.

**Measured** (24 December, Chrome on this PC, image `tests`, Python 3.14; in the running page, with `cp python deeper; printf '\000\025\023dolly.process.stack\001' >> deeper`):

| | Python as it is | with the section | natively (3.14.3) |
| --- | --- | --- | --- |
| nested `OrderedDict`s freed, and `repr` of as many nested lists | 1,000 yes, 2,000 status 126 | 2,000 yes, 4,000 status 126 | 200,000 freed; `repr` of 20,000 yes, of 200,000 `RecursionError` |
| `python -m unittest test.test_ordered_dict` | status 126 after 44 | 299 tests, OK | ends with a segmentation fault at another test, `test_issue148660_…` (guess: 3.14.3 is older than these tests of 3.14.11) |

What it costs, held against a copy with a section that means nothing, 10 runs each in turn, median (least to most) in ms:

| | without | with |
| --- | --- | --- |
| `python -c pass` | 44 (28-53) | 45 (38-68) |
| a sum over 2 million | 264 (222-302) | 257 (211-281) |
| `fib(24)` | 15 (10-18) | 15 (10-18) |
| 20,000 `os.stat` | 394 (276-414) | 365 (294-423) |

No cost to be seen. (The first runs of a new copy take twice as long, with either section: guess, the browser compiles it anew.) Memory: ten sleeping Pythons added 116 and 94 MiB to the page's process without, 102 with; a second
sample with it failed, the sleepers were already gone. So no difference seen, from three samples. Not measured: Firefox (the document says it gains nothing there), threads, signals while it waits.

**Still wrong with it.** At 4,000 Python dies instead of raising `RecursionError`. It looks at the C stack in its memory, of which it is told 8 MiB (`resource.getrlimit(RLIMIT_STACK)` says 8388608), and that one is far from full when the
browser's is. The 8 MiB are the linker's: `Python/ceval.c` (`hardware_stack_limits`) asks `pthread_getattr_np`, and Dolly's answers for the main thread `__stack_high - __stack_low`, the stack the program was linked with (`libc/musl/src/thread/dolly/pthread_getattr_np.c`); CPython has `PyUnstable_ThreadState_SetStackProtection` to be told another.
`ulimit -s` cannot tell it less: "limits are fixed". stack@0 (`stack-wrap`) continues on a fresh stack and would go deeper; not tried with Python, neither its size nor its speed.

**A smaller number.** A thread is told the stack it was made with, so `threading.stack_size(N)` tries it in the page (14:19, one run for each cell, 11 sizes from 128 KiB to 8 MiB, Chrome). Endless or 200,000 deep recursion, `RecursionError` in time:

| recursion through | Python as it is | with the section |
| --- | --- | --- |
| `repr` of nested lists | at no size, not at 128 KiB either | at no size |
| comparing two dicts that hold themselves | at no size | at 128 KiB only |
| `json` with a `default` that never ends | at no size | at 128 KiB only |
| `__getattr__` and `__repr__` written in Python | up to 768 KiB | up to 1,536 KiB |

Every other cell is status 126. Natively all four with 512 KiB would raise (two tried, both do). So the stack in memory says little about the browser's: the calls inside `repr` or a comparison leave nearly nothing in memory (their locals live in
the browser's stack), and no number told is right for both kinds.

**The same gap elsewhere.** Neither the section nor stack@0 in the recipes of: `lua`, `lua5.5`, `ocaml`, `qjs`, `janis`, `ladybird-js`, `nvim`, `zsh`, `sqlite3`, `duckdb`, `cmake`, `typst`, `rustc`, `cargo`, `go`. They have one of them: the compiler, `emacs`,
`emacs-gtk`, `donna`, `lean`. Read from the recipes only; whether each of them needs it was not tried, and some guard themselves with a count of their own.

**Ways to do it**
1. The section in Python's link, one line of `demos/python`, as Emacs has it: `__asm__(".section .custom_section.dolly.process.stack,\"\",@\n.byte 1\n");`. Twice the depth, no cost seen, rebuilds Python and what stands on it.
2. **Telling Python a smaller stack does not do it** (tried after I had proposed it here; see "A smaller number" below).
   What is left is counting the C calls instead of measuring the stack in memory, in `_Py_ReachedRecursionLimitWithMargin` (`Python/ceval.c`): a change to CPython. Not tried.
3. stack@0 for depths as natively. Biggest work.

**How to know it's done.** `python -m unittest test.test_ordered_dict` says OK in the page, and `repr` of 200,000 nested lists raises `RecursionError`; status 126 does not come.

The `tests` image has the section since 24 December in a copy of Python of its own (`demos/sweep`, branch `swarm/sheet`); `demos/python` is as it was.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
