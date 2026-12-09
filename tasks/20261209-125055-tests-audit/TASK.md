# Tests: each one earns its time, and testing no longer slows iteration

- STATUS: OPEN
- PRIORITY: 300
- TAGS: tests,iteration,audit,0.1.11

## State (9 December 2026)

Open. The owner, 9 December: "organize an audit of all tests. Are they adding value? Are they too
slow? etc. Testing slowing things down is the main concern right now." A Fable agent runs the
audit (branch audit/tests, worktree work/tests-audit).

## Questions for every test

- What does it prove that no other test proves? A test that repeats another's ground, checks
  implementation spelling or wording (AGENTS.md: not wanted), or never failed for a real defect
  is a candidate to remove.
- How long does it take, alone and in a round (round logs in work/night-1201/build/, Grafana on
  127.0.0.1:3000)? Where does the time go: image boot, fixed sleeps, deadlines, rebuilds?
- Does it wait by sleeps or pixels where the program has a signal (see no-flaky-tests)?
- Which stage runs it (source, artifacts, suites, demos, GPU), and could it run on the build VM
  (task macbook-offload) or in parallel?

## Done when

- Every test file has a verdict (keep, speed up, merge, remove) with its measured time, in this task.
- The confirmed removals and speed-ups are merged, and a round's test stages take measurably less
  time than round 10o's, recorded here.
