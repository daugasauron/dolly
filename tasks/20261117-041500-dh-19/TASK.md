# Deep hedger: one price of risk does not give AAPL's spreads their shape

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: dh,demo

## State 2026-11-18

Answered in part by the night of 2026-11-17 (task dh-36). One number for the name still does
not give the spreads their shape (the miss 1.2 to 1.4 in log units under any closure). A floor
of a tick and a number for each expiry do, out of the money, within a factor of 1.3 for the
middle half of the contracts: the spreads differ by expiry (monthly, weekly, odd-dated) by more
than any risk does, and are flatter across strikes than any risk. In the money the market's
spreads stay ten to thirty times wider than the model's. Left: which closure (task dh-37).

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 17 November. The deep hedger ships as it is in v0.1.10; its open questions stay above for when it resumes.
