# Deep hedger, for the owner: the illiquid name was never tested

- STATUS: CLOSED
- PRIORITY: 70
- TAGS: dh,owner

Conflict 5 of `demos/deep-hedger/THEORY.md` (section 5; decision 21).

- **The point of the model:** "one of the main points is for this to work on semi illiquid names
  (I don't care about SPX etc..)" (cher, 2026-03-23); "Thats EXACTLY the point of the whole
  model" (cher-sim, 2026-05-23, of wide spreads).
- **First the liquid one:** "the first part is just to model liquid options correctly using this
  model, thats my goal" (codex-2, 2026-07-17); "Start with a name that is very liquid."
  (2026-11-16).

## State 2026-11-17

Every project, this demo included, ran AAPL or another liquid name. The demo's result there is
that one risk price does not give the market's spreads their shape (task dh-19); the claim that
spreads are what manufacturing costs is about names where they are wide, and has no run.

For the owner: which name, and from where. The demo's source serves any US symbol with a token
(task dh-20); a Japanese single name, the product the owner described on 2026-04-04, needs
another source.

## Decided 2026-11-17

The order is the owner's: "Start with a name that is very liquid." (2026-11-16), after "the
first part is just to model liquid options correctly using this model, thats my goal" (codex-2,
2026-07-17). So the liquid name first, which is what the demo does; the semi-illiquid name stays
the point and this task stays open as work, not as a question. It needs quotes the page can
read for such a name (task dh-20: a token for any US symbol; another source for a Japanese one).

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 17 November. The deep hedger ships as it is in v0.1.10; its open questions stay above for when it resumes.
