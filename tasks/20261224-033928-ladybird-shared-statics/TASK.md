# In Ladybird a page and its Web Worker share one queue of IndexedDB requests, because our script skips static variables in headers

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: audit,ladybird,threads,parked

## State
Found by reading, 24 December 2026, at main 028f52172 (the sources are those staged for edf841846, round/0.1.12). Nothing is changed.
- **Proven from the sources:** the variables below are one for all threads.
- **A guess until it has run:** what a person sees of it. A test waits in the queue (`work/swarm/audit/scratch-A4/shared/shared.mjs`, result in `result.txt` beside it): the page and its worker each open a database 300 times, once with the same name, once with two names.

## The finding
Upstream, each tab and each Web Worker has a process. Here they are threads of one process, so `demos/ladybird/dolly-thread-local.py` makes the static variables of eight directories one for each thread. It misses three kinds:
1. **Headers.** It reads `*.cpp` only (`target.rglob("*.cpp")`).
2. **Members of a class** ("static members, which stay as declared"). `VM::s_the` was done by hand.
3. **Directories not in its list**, such as `Libraries/LibXML`.

What is left shared, of what I read:

| where | what | what can go wrong |
| --- | --- | --- |
| `LibWeb/IndexedDB/Internal/ConnectionQueueHandler.h:23` | the list of open requests, by origin and database name | A page and its worker (or two workers) that open the same database use one queue without a lock. When one's request is done, `RequestList::maybe_process_next_request` starts the next one: it may be the other thread's, and its JavaScript objects are then used on the wrong thread. The databases themselves are one for each thread (`Database.cpp:20`). |

Two more are shared and harmless today, since all tabs live in one WebContent here (`LibWebView/Application.cpp:696`) and a worker does not reach them, as far as I read: the last named entity of an XHTML page (`LibXML/Parser/Parser.cpp:86-87`) and the object for an invalid CSS value (`GuaranteedInvalidStyleValue.h:18`), whose references are counted without atomics. They become faults on the day a tab gets a thread of its own, which the script's own comment says is possible already.

`EmptyOptionalStyleValue.h:17` is of the same kind and is not called from any `.cpp` in LibWeb. The counters (`PrivateEnvironment::s_next_id`) do no harm. The list was made with `scratch-A4/statics.py`; it finds the plain forms only.

## Ways to reconcile
- **Recommended:** let the script read headers too, for variables inside functions, and add `Libraries/LibXML` to its list. Then look at its dry run once: what must stay shared goes in its `SHARED` list. It rebuilds Ladybird alone, no core.
- Three more lines in `ladybird-dolly.patch`. Smaller today; the next upstream version can bring a fourth.

## Done when
A page and its worker each open the same database 300 times in Dolly's Ladybird, and all 600 succeed.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
