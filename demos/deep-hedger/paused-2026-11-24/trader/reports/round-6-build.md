# Round 6: the build to test

Address: http://127.0.0.1:9060/deep-hedger/

(A copy that does not change during the session, served by the user unit `dolly-dh-ui-serve`; its
folder and commit are in the last line of this note.)

## What changed since round 5's build, for judging realism

- **Smile**, a new tab after Chain: for each expiry the three numbers a trader quotes a smile by
  (volatility at the money, risk reversal and butterfly, at 25 and at 10 delta), from the bids'
  curve to the asks', the market's beside the model's, red where the model's lies outside the
  market's by more than a quarter of a point; the level and the slope by expiry as two plots.
- **Stock**: a line in plain words above the plots (what a fall of two usual days' size does to
  the next day's volatility, how many days a burst takes to be half gone, where the typical path's
  volatility ends). The right-hand plot shows the 28 paths as they come and their median, bright:
  round 5's plot had the batch's ten lowest and ten highest stock paths drawn over the others in
  colour, and those are the wild ones. The table has three more columns: the volatility, skewness
  and excess kurtosis of the stock's whole move from today to each expiry. Its definitions say
  that its yearly volatility counts business days and Black's on Chain counts calendar days.
- **Fit**: the column beside the quotes' forward is the model's own forward, from its prices by
  put-call parity, with its distance from the quotes'. A line under the table says where the
  model is off and which way: far puts, near puts, near calls, far calls, the model's middle less
  the market's, in market spreads.
- **No vega, no theta**: the Table's and the Hedge tab's first lines say that the model has none,
  and "more" on each says why and what stands in their place.
- Hedge: the "stock 1% lower / higher" line is shorter, so that three plots abreast show it whole.

## What to ask the trader this round

The same five realism items. Besides: whether the Smile tab's numbers are the ones it would quote
and whether they agree with what it reads off the Chain; whether the Stock tab's new line and
plot change round 5's verdict on the volatility paths (the median path's volatility, measured
over ten reports, stays at 0.86 to 0.90 of the start's; a spike is at 0.71 of itself five days
later); whether the explanation of the absent vega and theta is one a trader accepts.

Served from `work/dh-ui/build/dh-ui-evidence/frozen-7`: `feature/dh-ui` at f7b8b4420.
