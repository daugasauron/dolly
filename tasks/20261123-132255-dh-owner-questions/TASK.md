# Deep hedger, for the owner: the volatility start, the clustering parameters' form, the spread per expiry

- STATUS: OPEN
- PRIORITY: 120
- TAGS: dh,owner

Raised by the deep hedger's developer agent with round 9's build (2026-11-23, feature/dh-ui
d1336d737), after reconciling THEORY.md with the owner's digest (work/dh-trader/OWNER-INPUT.md):

1. Should a path's volatility start from where the stock's last days left it (a short window of
   recent returns, allowed by the owner on 07-25, against historical returns as input on 09-07), or
   at the stock's usual level as now?
2. Are the volatility state's exponential-memory equation and its three numbers, read off the
   stock's history by likelihood, acceptable as the clustering parameters, or should they be
   "pure" moments, as asked on 07-25?
3. Should the spread stay one number per expiry, or be the network's output, as proposed on 11-18?
4. With volatility clustering taken from the stock's history (decision 34), the smile's slope has
   nowhere to go but each day's shape, which then leans far more than the stock's own days do
   (round 10: the model's days skew -0.5 to -1.5, AAPL's calmed days -0.11). Should the slope be
   allowed to sit there, or come from somewhere else, such as the spread? (raised 2026-11-23,
   with round 10's build, feature/dh-ui 47ea217e4)

## Done when

Each answer is recorded here and in THEORY.md with the owner's words and date, and the model
follows it.
