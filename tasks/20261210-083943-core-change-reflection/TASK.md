# Reflection: why the small core keeps changing, the impact of each change weighed before it is made, and fewer rebuilds

- STATUS: OPEN
- PRIORITY: 320
- TAGS: iteration,core,decisions,0.1.11

## State (10 December 2026)

Open. Filed by the owner's request, after round 11b had started on two days of merges that again
included core changes, so every image rebuilds.

The first rule is in force. The owner agreed with the analysis ("Put this in AGENTS.md or something,
this is incredibly important"): AGENTS.md's "Changing the core" (c3beaec0a). Each core change's
impact is weighed before it is made, never for convenience, a core fix's cause is found, and core
changes are batched into a round of verified work. The reflection itself (the classification and
the rest) is still to do.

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
