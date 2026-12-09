# Deep hedger: options as hedge instruments

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: dh,demo

## State 2026-11-18

Not built in the night of 2026-11-17: the hedger still trades the stock alone, the one
simplification of that night's model against the conversation's settled points
(`demos/deep-hedger/THEORY.md`, section 7). What that night adds to it: a day's middle `V_t`
is now measured (`carry`), so each day's quote of each contract exists as a number of the day's
stock and volatility state, which is what a book would trade at.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 17 November. The deep hedger ships as it is in v0.1.10; its open questions stay above for when it resumes.
