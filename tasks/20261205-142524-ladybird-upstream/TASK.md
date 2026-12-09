# Ladybird at upstream's current source, past July: after 0.1.10

- STATUS: CLOSED
- PRIORITY: 60
- TAGS: ladybird

The owner, 5 December 2026: "ladybird - file a task, but not now."

Ladybird in Dolly is built from upstream's commit of July 2026, `48f845b3b4c2`
(`demos/ladybird/source-pins.sh`, `DOLLY_LADYBIRD_COMMIT`), with `ladybird-dolly.patch` and the Qt
frontend. Moving the pin to upstream's current source was estimated at 2 to 3 days and high risk:
- the patch has to be rebased;
- upstream's build, its dependencies (Skia, Qt and the rest) and its process model have moved since
  July;
- the threads and SIMD work done for Dolly has to follow.

No task held this after ladybird-frontend closed (task hygiene, 5 December).

Done when Ladybird builds from a pin of upstream newer than November 2026, and
`demos/ladybird/test/*` pass in Chrome and Firefox. Not before 0.1.10 is released.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 5 December. Ladybird ships as it is in v0.1.10.
