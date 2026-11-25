# Round 10: the build to test

Address: http://127.0.0.1:9060/deep-hedger/

(A copy that does not change during the session, served by the user unit `dolly-dh-ui-serve`:
`/home/daug/dev/dolly/work/dh-ui/build/dh-ui-evidence/frozen-12`, commit `47ea217e4` of
`feature/dh-ui`.)

## What changed since round 9's build

- **The stock's own figures, like for like** (round 9's item 4), on the Stock tab:
  - the white line now says that the model's answer to a fall and to a rise, and how long a burst
    lasts, are AAPL's own numbers, the same ones, not a separate fit;
  - the left plot has a broad grey curve under the periods' distributions: AAPL's own days with
    the clustering taken out, which is what a period's distribution is to be compared with;
  - the table has two more grey rows: all fifteen years of AAPL's days, and those days with the
    clustering taken out.
- **The typical path's volatility falling to 0.75 of its start** (item 9): traced and mended. It
  was a fault of the build, not a view of the model's: every day was measured against the stock's
  long-run usual day, so in a calmer market every day counted as a quiet one and volatility sank.
  A day is now measured against its own period's days. In my look at this build the typical path
  ended at 1.03 of its start; in a longer fit, 0.93.
- **The fit to the quotes** is a little closer for it: the misses a twelfth smaller than in round
  9's build, the far puts a little higher in the market's band, the same share inside.

Not changed: the long smiles' curvature and the far wings (items 1, 2), a day's skew (3), the
spreads' form (6, 7).

## What to ask the trader this round

With the grey curve and the new rows: is one day's distribution the stock's (its peak, its lean,
its tails)? Is the clustering the stock's? Is the typical path's volatility now believable? And
its ten least realistic things again, against EXPECTATIONS.md.
