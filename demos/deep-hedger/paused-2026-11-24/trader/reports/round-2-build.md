# Round 2: the build to test

Address: http://127.0.0.1:9060/deep-hedger/

(A copy that does not change during the session: `work/dh-ui/build/dh-ui-evidence/frozen-2`,
served by the user unit `dolly-dh-ui-serve`. It is `feature/dh-ui` at `b272a58cf`.)

## What changed since the tool the trader saw (0.1.8)

The screen
- Tabs, in this order: Chain (Volatility and Price as one tab with a switch), Table (was Quotes),
  Picks, Hedge, Spreads, Stock (was Law), Fit, Network. Each begins with a grey paragraph: what it
  answers, how to read it, what a click does.
- A line under the buttons says what is shown: the symbol, the stock's price, when the quotes are
  from, how old they are, and that without a token it is the last session's close.
- Buttons: Fit, then Pause and Resume in its place, and Start over beside it. Pause holds the fit
  at its next report: the numbers stay still, and a contract selected while paused is still shown
  on the Hedge tab. Start over is what pressing Fit again used to do.
- One selection for all tabs: a click on a contract (a bar or circle of a plot, a row of the Table,
  a row of Picks) selects it, up to three; they are named under the buttons, each with an x to
  drop it, and marked on every tab. Plots are narrowed to one expiry with "expiry: all, Nov 23, ...".

The words and the numbers' dress
- One vocabulary: market bid/ask, model bid/ask, break-even (to buy, to sell), inside, risk and
  risk left, noise, worst 1 in 20, days paid for, sell at bid, buy at ask.
- One meaning a colour: grey the market, blue the bid's side, orange the ask's side, green a gain,
  red a failure.
- Strikes in dollars on the axes, volatility in percent, dates as "Dec 11", contracts as
  "Dec 11 300 call"; prices on a logarithmic axis.

From round 1's ten
1. The Hedge plot of a put sold is drawn (below zero: short stock), with the holding now and the
   Black delta in its title.
2. Pause, Resume, Start over (above).
3. The fit's line says it has no last iteration and when it has settled; Picks shows each gain's
   noise, gain / noise, and in how many of the last ten reports it was a pick; Hedge's averages
   carry their noise.
4. A model bid under zero reads "none"; the pointer's box splits a model quote into break-even and
   risk charge. The fit's own numbers (share inside, spreads) are shown as they are.
5. Picks begins with "not advice: on AAPL's history such picks did not hold up".
6. A pick's row selects it; the Table sorts by a click on a header and filters by expiry.
7. Added: the stock's price, strikes in dollars, the Black delta beside the model's holding, "a
   listed contract is 100 shares". Not added (they are the model's, not the screen's): other
   greeks, exit before expiry, commissions, multi-leg tickets.
8. "Deviation" no longer stands alone; "risk left", "the floor" and the three closures are each
   said in a clause where they appear; Law is Stock.
9. The chain's line (above); the token's field reads "none needed for AAPL".
10. A failed symbol says why in a sentence, in red, says AAPL is still shown, and leaves the fit
    running.

## What to ask the trader this round

The same five tasks. Besides: whether the first paragraph of each tab is read and helps or is in
the way; whether Pause is found without being told; whether the selection is noticed.
