# Round 8: the build to test

Address: http://127.0.0.1:9060/deep-hedger/

(A copy that does not change during the session, served by the user unit `dolly-dh-ui-serve`:
`/home/daug/dev/dolly/work/dh-ui/build/dh-ui-evidence/frozen-10`, commit `718a21a3f` of
`feature/dh-ui`.)

## What changed since round 7's build

The model only; the screen has one new sentence (Stock tab, "more").

- **One day's distribution** (round 7's item 1): the two needles were the model's own, not the
  plot's. They are gone: a day's distribution is now one hill, flat on top. The fit to the quotes
  is the same with and without them (the quotes say little about one day's shape), and the Stock
  tab's "more" text says so.
- **The days' tails** (item 3): fatter with the needles gone; in a 1,300-iteration fit the days'
  excess kurtosis by period was 1.9, 5.4, 3.1, 2.3, 8.9, 6.6, 3.1, 2.9, where round 7 saw 1.5 down
  to -0.2.
- **Persistence** (item 5): a little shorter than in round 7, half gone in about 11 days.

Not changed: the reaction to a rally (item 2), the far wings (4), the fit's share (6).

## What to ask the trader this round

Whether one day's distribution is now one a stock could have; whether the days' tails are
realistic against AAPL's own two rows; and its ten least realistic things again.
