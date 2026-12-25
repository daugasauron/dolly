# deep-hedger

A day's bids and asks of an option chain go in. Out comes what the stock's days would have to be
like for hedging each contract to cost just that. The hedger decides by itself, a small net, when to
trade the stock, the contract itself or its neighbours, at the model's own quotes of that day; a
quote of today is made from tomorrow's, back from each contract's last day.

A price is an expected shortfall: what a book is out of pocket by on average when the luckiest
outcomes are left out, and so is what the hedger learns to make small. How many are left out, the
confidence level, is one number for the chain. Every contract has a level at which its spread is as
wide as its quote; the chain's is one that a tenth of them lie below, so at most of the quotes
hedging is no dearer than quoted. An expiry's own, its middle contract's, is on the screen and
prices nothing. To know a price at every level half the futures' books learn at others than the
chain's.

A bar can be pulled: its quotes go up or down as swings a year, the call and the put of a strike alike and those beside it
less, and the learning goes on from where it is with the new quotes. Nothing else changes: the price is still what
hedging costs. Quotes that no futures can pay stay red.
Put back, the learning goes on from where the first pull left it.

- `law.mojo`: the kernels; `fit.mojo`: a step; `hedger-fit.mojo`: the learning, a report a step.
- `pictures.mojo`, `hedger.mojo`: the screen, on [whitney](../whitney).
- `chain.mojo`: a chain as a text file, its format.
- `MADE-UP.chain`: the chain `deep-hedger` shows, no market's. `made-up.mojo` wrote it on a PC: the
  model's own quotes under futures written down there, with bigger days between the 9th and the 14th.
  So one can see whether the fit finds them again. The practised hedger quoted it: a less practised one
  quotes wider, and the fit takes that for more risk.
- `SCHOOL.nets`: the hedger as it begins, practised with `made-up.mojo` on another made-up chain with
  plain days (`mojo run made-up.mojo SCHOOL.chain 1500 SCHOOL.nets practise`). It says how to hedge, nothing of
  `MADE-UP.chain`; the futures always start from a bell. Another size of net in `law.mojo` needs it anew.

What a trade of the stock costs is assumed: half a cent a share, a spread of one cent, for every
name, because the saved chains lack the stock's own bid and ask. Every spread the model makes grows
out of that number. A book may trade its own contract and the seven most like it, not all of them,
for speed: with the whole chain to choose from the spreads came out up to a third narrower.

Images:
- `hedger`: an option chain turned back into the stock's futures, by hedging it
- `deep-hedger`: hedger as the page, with a made-up chain
