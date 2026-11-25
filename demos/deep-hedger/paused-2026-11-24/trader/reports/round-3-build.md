# Round 3: the build to test

Address: http://127.0.0.1:9060/deep-hedger/

(A copy that does not change during the session: `work/dh-ui/build/dh-ui-evidence/frozen-3`,
served by the user unit `dolly-dh-ui-serve`. It is `feature/dh-ui` at `3f858f776`.)

## What changed since round 2's build

From round 2's ten
1. One average a trade: the Hedge tab's averages and noise are now the same numbers as the Table's
   and Picks' (the report's, over its twenty batches of paths). The histogram is said to be the
   last of those batches.
2. and 3. The line under the buttons and the Fit tab now count the model's break-evens inside the
   market's bid and ask (about 95%), beside the share of its bids and asks (about 66%), and the Fit
   tab shows the market's and the model's spreads out of the money and in the money apart. `[more]`
   on the Fit tab says why.
4. Unchanged: the picks are the model's.
5. Not added. The commission's arithmetic is in `[more]` on Picks and Hedge.
6. Under each hedge plot's title: what the model would hold were the stock 1% lower or higher
   today, beside Black's deltas there. The pointer on a hedge plot shows the day and the holding in
   a box.
7. Unchanged: the number is the model's (measured: it moves by 0.007 from report to report around
   zero).
8. A pick whose gain is within twice its noise is faint. After Pause the line reads "Pausing at
   the next report" and then "Paused".
9. Unchanged.
10. Each tab starts with one or two grey lines; the definitions are under the pointer on `[more]`
    at the start of those lines. A closure's number reads "charge: 0.017 of a day's risk" or "out
    after 3 days". Days under a hundredth read "< 0.01". "Start over" stands apart from "Pause".
    After a failed symbol the symbol's box returns to what is shown.

## What to ask the trader this round

The same five tasks. Besides: whether `[more]` is found and used; whether the two "inside"
numbers on the Fit tab read as one story or as two; whether the hedge's "1% lower, 1% higher" line
answers what was missed about greeks.
