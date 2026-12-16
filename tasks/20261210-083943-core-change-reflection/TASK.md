# Reflection: why the small core keeps changing, the impact of each change weighed before it is made, and fewer rebuilds

- STATUS: OPEN
- PRIORITY: 400
- TAGS: iteration,core,decisions,0.1.11

## State (15 December 2026)

Open. The reflection is written (below), the owner agreed, and AGENTS.md's "Changing the core"
(c3beaec0a) is in force: rules 1, 2 and 7. Since then round 11n carried one large verified batch.

Left, in order:
- Rule 6, the one that serves the product: review each host contract, the commands and libc's
  surface against what apps asked of the core since v0.1.9 and against the home planner's
  workarounds (a pane fed through files because Godot's pipes fork; wheel-before-move), and
  propose each generalization to the owner as one batch: transfers as streams or descriptors,
  standard file metadata, the driver's standard flags, full key state.
- Rule 4: a core smoke of real programs (CPython, Lua, a session's start, a C++ program, Slop's
  tests) that a seed-reaching change passes before it joins a batch.
- Rule 3: done, `scripts/core-impact.sh [BASE [HEAD]]` (9c45a8454) says what a branch rebuilds.
- The EDQUOT leftovers queued below.

## The reflection (10 December 2026, 18:00)

Evidence: work/evidence-2026-12-10/core-reflection/: core-changes.tsv (119 commits since v0.1.9,
classified) and summary.md. Lane A's identity analysis is in rebuild-only-changed.

**Numbers:**
- 11 full rebuilds in 9 days since v0.1.9: about 75 h of image stages before 11b, plus the release's
  reruns (18 h of suites, 24.5 h of GPU stages).
- 119 core commits:

  | class | commits |
  | --- | ---: |
  | gap | 61 (39 from the two owner-set projects, arch-06's libc and the limits) |
  | late-bug | 27 |
  | release | 12 |
  | convenience | 10 |
  | refactor | 8 |

- 60 commits reached the seed.
- 11b's first 59 unchanged images: 49 byte-identical to 11a. The rest differ only in /bin/dollyfile
  and the seed compiler.

**Root causes:**
1. **The core's interfaces are not generic enough, so apps change the core for simple things.**
   The owner, 10 December, about 18:10: "I agree in general with your analysis but I disagree with this framing. Yes,
   this is by design. Yes that means everything needs to be rebuilt. The problem here is not the
   design, it's that the interface is not generic enough, meaning apps feel like they need to change
   the core for simple things. I don't have to patch the linux kernel to make a loading bar show up
   in my app..."
   - That a seed change rebuilds every image is by design and stays.
   - What went wrong: packages@0's fetch was one call that returned when the whole file was in. A
     stream (a descriptor that yields bytes as they arrive) would have given amy its counter with
     no core change.
   - The same holds for others:
     - the upload's file name changed a function's signature;
     - gpu@0 gained the device's name for one caption;
     - `cc` grew flags one audit finding at a time;
     - AltGr took four commits.
   - Each was an app's case put into an interface that should have been general from the start.
2. **A libc or compiler change costs two rounds**, the second for the seed compiler's fixed point.
   Rounds 4, 6, 9 and 11b are mostly that. No commit and no decision weighed it.
3. **The core's own tests don't run real programs before a round, so rounds search instead of
   confirm.**
   - 27 late bugs. libc-test passed while round 1 found CPython spinning for 2 h 19 min, sessions
     dying at start and Lua unable to load a library.
   - A function signature changed without a version bump (upload). A read loop contradicted its
     comment (found by a benchmark).
4. **Polish and convenience entered the core one change at a time**, each from an audit, a demo,
   a video or a quick merge:
   - cc -static's three lines;
   - amy's counter;
   - AltGr's four commits over five days;
   - gpu@0's four commits in one day whose net is the first;
   - the device name for a caption.
5. **The coordinator, me**, merged core changes as they came, started rounds for few changes, and
   reported their impact afterwards. A seed change on main also makes every agent's targeted build
   rebuild everything, so lanes had to work from old images and stop for rounds.

Then, on amy's progress: "Regarding this, I think the interface was good, and then it got improved,
the ordering here makes sense. What doesn't make sense is that this small change cost the whole app
10 hours. So yes I agree with the design of bundling core changes together before a rebuild." So the
packages@0 change was a fair improvement of a good interface. What was wrong was that a small core
change went into a round on its own. **Agreed by the owner:** rules 2 and 7, bundling core changes
on core/next and rebuilding only for a large batch. They take effect when 11b ends: main is then the
round's commit, and core/next starts from it.

**Rules, proposed** (the first is in force since c3beaec0a):
1. AGENTS.md "Changing the core": weigh impact first, never for convenience, find a core fix's
   cause, batch.
2. **A seed-reaching change never lands on main alone.** It waits on one branch, core/next, until
   the next round's batch. Main stays buildable on the last round's images, so every agent's
   targeted build stays cheap.
3. **Every core commit's message says what it rebuilds:** "Rebuilds: every image", "N images" or
   "none". A libc or compiler change adds "two rounds". scripts/core-impact.sh BASE prints it for
   a branch, and I run it before every merge.
4. **Before a seed-reaching change joins core/next, it passes a core smoke** in a slim tree:
   targeted builds and runs of the real programs that found the late bugs (CPython, Lua, a
   session's start, a C++ program, Slop's tests). The round then confirms.
5. **Core findings from audits and demos go into the core queue and are judged together**, not
   fixed one by one the day they're found.
6. **Make the interfaces generic (the owner's framing).** Review each host contract and the
   commands' and libc's surface against what apps asked for since v0.1.9. Where a class of need
   reached the core, generalize the interface once, so the next app needs nothing:
   - packages@0 and other transfers as streams or descriptors;
   - files with standard metadata;
   - the driver accepting the standard flag set;
   - input carrying full key state.

   The API's shape is a user-led design decision (AGENTS.md): each generalization is proposed to
   the owner, batched, and lands in one round. In AGENTS.md since 18:11.

   Narrowing the seed's reach (B, module headers out of the seed; the base toolchains' contents)
   treats the cost, not the cause. It is held, not merged.
7. **A round runs only for a large batch whose every change was verified**, at most once per
   release unless the owner says otherwise. No series of re-confirming rounds: the fixed-point
   round is planned with the batch that causes it.

## Queued for core/next

- Since 81d6853b6 the page produces no EDQUOT. Still to remove:
  - the EDQUOT mapping in host/http/http.h and host/http/libcurl.c (seed-reaching);
  - dolly-http-0.wat's comment line;
  - amy.c's reload message for a quota refusal.
- libc: a `sched_getcpu` that answers ENOSYS. musl's `sched.h` declares it under `_GNU_SOURCE`, the
  libc leaves it out (omit.txt), so a program that calls it, as DuckDB's scheduler does, fails to
  link; the porting rules ask an unsupported operation to fail explicitly. DuckDB's recipe carries
  the shim until then (tasks/20261214-224456-duckdb).
- cc: a `-L` directory is searched after `/usr/lib`. programs/compiler.cpp names `/usr/lib` (and
  the DSO link the process sysroot too) ahead of the inputs, and lld searches `-L` directories in
  command-line order; POSIX c99 and Clang search the user's first. A builder holding two libraries
  of one name links `/usr/lib`'s. imgui-x11 had linked sdl2's libSDL2, without X, for
  sdl2-x11's: it ran on the page, never as an X client, unseen because nothing ran it. Its recipe
  names the archive by path until then (lane B, 15 December). The fix: the default directories
  after the inputs. The test: two archives of one name, `-L`'s is linked.
- cc: accept `-Xlinker ARG` as Clang's driver does (today only `-Wl,ARG`, `-l` and `-L`). The
  mojo package works around it, turning `mojo build -Xlinker ARG` into `-Wl,ARG` (lane A,
  15 December); the driver should take the standard flag.

## The owner's words (10 December 2026)

- "How does a rebuild still take 8-9 hours??? thats crazy"
- "It feels to me that you do one or two small changes then spend 10 hours doing nothing.. I want A
  LOT OF PROGRESS before warranting a rebuild, and I want confidence before doing it... Last release
  it feels like you spend 3 days "rebuilding""
- "I understand rebuilds are sometimes warranted, especially if some core low level thing
  changes.. but you don't reflect on the impact of changes I feel. The idea is that the better the
  SMALL core becomes, the less the core should need to be changed. If you need to make "core fixes"
  something is wrong with the development process. I'm okay with it this time but my patience is
  running out. Add a a reflection task based on this conversation."

## What happened (facts to start from)

- A round costs 8-9 h: images 6.6 h (336 images, 25.8 h of work, 4 slots), then the suites and the
  GPU stage. Any change to a seed-reaching core source rebuilds every image (rebuild-only-changed,
  2185e842f, has the measurements).
- Core changes since v0.1.10 (9 December), each rebuilding everything:
  - **4bc410683, 9f52e1a70** (9 Dec): Slop and the commands, the Fable audit's points (silent
    differences, `amy which`, Slop's 127 hint, curl's -w, cc -static). They rode round 11a.
  - **17ffef013** (9 Dec): `programs/dollyfile.c` writes a SOURCE row's file once, so large model
    files fit kernel memory.
  - **2cf9fb23f** (10 Dec): amy's install progress. It changed the packages@0 contract and
    `host/packages/packages.h`, which is seed source, to show megabytes during a fetch.
  - **7c352d09d** (10 Dec): gpu@0 names the device. Not seed, but a contract's meaning changed for
    one video's caption.
  - Earlier: the arch-06 rounds 2 to 7 (3 to 6 December), each a seed round; the 0.1.10 release
    rounds 10h to 10o.
- The pattern the owner sees:
  - a feature or demo asks for something;
  - the fix goes where it is quickest, often the core;
  - the impact (a full rebuild, another round, sometimes a second round for the seeds' fixed
    point) is noticed afterwards, not weighed before.

## Questions to answer

1. For each core change since 0.1.9: what asked for it? Could it have lived outside the core, in a
   package, a demo, the page or a tool? Was the rebuild weighed before it merged? Classify each:
   - a real gap in the core's contract, which the core should have had;
   - a convenience that could have been elsewhere;
   - a bug the core's own tests should have caught earlier.
2. Why does the core still need "fixes"? Which parts change most (commands, Slop, libc, the
   Dollyfile engine, host contracts)? Is a part in the core that should not be, given AGENTS.md's
   "minimal userspace"? Or is the core under-tested, so bugs surface late through demos?
3. What process makes core changes rare and deliberate? For example:
   - a core change carries an impact note before it is made: what it rebuilds, why it cannot live
     outside the core, what else it is batched with;
   - core changes wait in a queue and land together, once per release at most, unless the owner
     says otherwise;
   - agents' briefs say that a core change needs the coordinator's decision first;
   - a check flags a branch that touches seed-reaching paths, before merge.
4. What should move out of the seed's reach, so that a change there no longer rebuilds everything?
   (rebuild-only-changed covers the mechanism; this covers which code belongs where.)
5. What does the coordinator (the main session) do differently: when to say no to a core change,
   how to batch, how to report impact to the owner up front?

## Done when

- A short written reflection in this task: the classification of each core change since 0.1.9,
  the root causes, and the rules adopted.
- The rules are in force: in docs/development.md where they concern contributors, and in the
  coordinator's memory and agent briefs where they concern how work is run.
- Something that makes a core change visible before merge, kept small.
- The owner has read it and agreed.
