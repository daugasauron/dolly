# Round 2: a trader's second session with the deep hedger

One sitting, about 20 minutes at the screen, at http://127.0.0.1:9060/deep-hedger/. AAPL only, no
marketdata.app token. Nobody told me what had changed; what follows is what the screen showed.

Short answer: this time I got through all five without getting stuck. The screen now says what the
data is, the fit says when it has settled and can be paused, a pick can be clicked, and the hedge
for my put is there as a number: "stock held, now -0.33 (Black delta -0.25)". I still would not put
money on its prices, for the same reasons as before: two thirds inside the market, spreads a
fraction of the market's, and its own history saying the picks lose. And I found one new thing
that stops me cold: two tabs give different average results for the same trade.

## The five tasks

### 1. Show AAPL's options and the tool's own prices: managed, about 3 minutes

- The token box now reads "none needed for AAPL" (`shots/052.png`). Good; no doubt left.
- After "Load quotes" the top line says: "AAPL at $349.17, quotes of Thu Nov 19 21:00 UTC, 33
  hours old (without a token the service gives the last session's close, not live quotes). 208
  contracts of 8 expiries are kept." and under it "Fit gives the model's prices."
  (`shots/053.png`). That is the stock price, the age of the data and the next step, all of which
  I missed last time.
- The first tab is now "Chain": implied volatility in percent against strike in dollars, with
  "price, on a logarithmic scale" as the other choice and a row of expiry buttons.
- I pressed "Fit". Twenty seconds later the model's bid and ask lines were on the plots
  (`shots/054.png`), and the status read "Fitting: iteration 40, 2.7 a second; 65% of the model's
  bids and asks inside the market." Later "Still improving." and, at iteration 680, "Settled: it
  is no longer improving; the numbers still move with each report's paths, and Pause holds them
  still." (`shots/060.png`). That took about four and a half minutes. I knew when to look.
- The "Table" tab is second and has market bid, market ask, model bid, model ask per contract
  (`shots/056.png`). Its heading says what was kept and left out: "expiries 2 to 64 business days
  out, 13 strikes a side around the forward, bids of three cents or more; options are priced as
  exercised at expiry only, so in-the-money puts whose early exercise matters are left out, and no
  dividend is assumed before expiry."
- Where I hesitated: a tooltip for the Pause button sat over the status line while my pointer was
  on it (`shots/054.png`), and the early lines (iteration 40) look like prices but are not yet.
  The model bid for the Nov 23 370 call read "none" early on; I take that as "the model would not
  bid", which is better than last round's negative bid.

### 2. Find what is cheap or dear, choose a trade: managed, about 4 minutes

- "Picks" is the third tab (`shots/055.png`, `shots/060.png`, `shots/061.png`). Its first words
  are "What the model would trade, not advice: on AAPL's history such picks did not hold up (the
  table below)." Fair warning, in the right place.
- New columns that helped: "break-even", "average gain", "the same, bp", "risk", "noise",
  "gain / noise", "reports" ("10 of 10": in how many of the last ten reports it was a pick) and
  "near the money". With "gain / noise" and "reports" I could tell the steady picks from the
  passing ones. The list still moved (16 picks at iteration 60, 8 at 680, 9 after pausing, three of
  them "1 of 10"), but now I can see which ones to ignore.
- It is still nearly all "sell at bid" on far wings: Jan 15 430 call at 0.07 for +0.031, Dec 18
  410 call at 0.03 for +0.010. One to three cents on options worth three to thirty cents.
- I chose the same trade as last round, because it is again the only pick that is "near the
  money: yes", "10 of 10" and more than three times its noise: sell the Nov 23 342.5 put at the
  1.53 bid. Picks row: "break-even 1.487, average gain +0.043, the same, bp +1.23, risk 1.942,
  noise 0.014, gain / noise 3.2" (`shots/062.png`).
- Four cents against a risk of 1.94, two days to expiry over a weekend. As a trader I still would
  not do it. As the tool's best-supported pick it is the one to examine.
- Stuck on: "the same, bp" is "over the forward", so +1.23 bp of $349 is the same four cents. It
  took me a moment to see it was not a second, different number.

### 3. How it would hedge the trade and what it risks: managed, about 4 minutes

- I pressed "Pause" (the status became "Paused: iteration 720 ...") and clicked the pick's row.
  It highlighted and a line appeared: "Selected: Nov 23 342.5 put x" (`shots/062.png`). On the
  Hedge tab the contract was there at once, with the fit paused (`shots/063.png`). Last round
  this cost me the whole fit.
- The top plot is titled "Nov 23 342.5 put sold: stock held, now -0.33 (Black delta -0.25)". That
  is the answer I wanted: short 33 shares per contract sold, against 25 by the textbook. The axis
  now runs from 0 down to -1 and the lines are there. It holds more short stock than Black; I
  read that as the model's skew (a fall raises its volatility), which is how I would lean too.
- The lines stop at day 1 on an axis marked 0 to 2, so I see the opening hedge and one rehedge
  only. With a two-day option that is all there is, but the half-empty plot made me look twice.
- Risk, from the histogram: "sell at bid 1.53: average -0.022 (noise 0.065), worst 1 in 20
  -5.78" and "buy at ask 1.80: average -0.266 (noise 0.064), worst 1 in 20 -3.34". "Worst 1 in
  20" is plain now. I risk 5.78 a share in the bad twentieth to collect 1.53.
- **Here is the problem.** The Picks tab says this trade's average gain is +0.043 with noise
  0.014. The Table tab says "sell at bid +0.043, its worst 1 in 20 -5.780" (`shots/065.png`). The
  Hedge tab, same contract, same paused fit, says "average -0.022 (noise 0.065)", with the same
  worst 1 in 20 of -5.78. One screen says I make four cents, the other that I lose two, and the
  noise differs five-fold. I could not find words on the screen that explain two averages. If the
  Hedge tab's noise is the right one, the "gain / noise 3.2" on Picks is really 0.7 and the pick
  is nothing.
- I added a second contract, the Jan 15 410 call (`shots/064.png`): "Jan 15 410 call sold: stock
  held, now -0.01 (Black delta +0.03)". For a sold call I expect stock bought, a small plus. The
  tool starts very slightly short. It is one share per contract, but it is the wrong sign and I
  noticed. Its paths do climb towards 1 on the paths that end in the money. Here again Hedge says
  "average +0.031 (noise 0.038)" where Picks said +0.035 with noise 0.008.
- Still no gamma, vega or theta, no table of the holding by day, and nothing under the pointer on
  the Hedge plots. The hover box on the Chain tab does give "Black delta at the market's middle".

### 4. Would I trust the prices: judged in about 5 minutes; still no

- The fit is where it was. "66% of the model's bids and asks inside the market" at settling. By
  expiry on the Fit tab (`shots/057.png`): 75%, 77%, 73% for the three nearest, then 65%, 71%,
  56%, 52%, and 50% for Jan 15. Half of the January quotes are outside the market.
- The model's spread is still a fraction of the market's: "market spread 1.319, model spread
  0.425" overall; Nov 23 1.175 against 0.092. Nov 23 320 call: market 28.30 / 30.65, model 29.594
  / 29.661 (`shots/065.png`).
- The hover box on the Chain tab is now very good (`shots/066.png`): "Nov 23 337.5 put, forward
  $349; market bid 0.720 ask 0.800, volatility 29.9% to 30.9%; model bid 0.717 ask 0.807,
  volatility 29.9% to 31.0%; of which break-even to buy 0.759, to sell 0.766 (hedged to expiry,
  on average) and a charge for the risk of 0.041 a side". That answers last round's question
  about where the model's width comes from. Near the money, short-dated, model and market agree
  to a cent, and I would say so in its favour.
- It also shows the weakness: for that same put "sell at bid, hedged: average -0.046" and "buy at
  ask, hedged: average -0.041". Both sides lose at the market's prices, which is what I expect of
  a fair market and is the honest result. The picks are the few places where that is not so, all
  far from the money, where the fit is worst.
- The Spreads tab (`shots/059.png`) now asks a question I understand, "What do the market's
  spreads pay for?", and says the three explanations are "off by a factor of 1.57", "1.59" and
  "2.28". So the tool's account of the spread misses the market's spread by half again at best.
  That is a model of spreads I would not quote from.
- The wings on the Chain plots (`shots/054.png`): the model's ask line sweeps up through the
  faint in-the-money bars and the bid line stops short. The text explains both ("A faint bar: the
  bid is under the option's value at expiry and has no volatility. Where the model's bid line
  stops, the model would not bid"). Understood, but it means the model has no opinion I can use
  on a third of the screen.
- The history table and its verdict are unchanged: "the picks did not hold up ... The model's
  stock hedge is no better than a Black-Scholes delta." My -0.33 against -0.25 above is therefore
  an opinion the tool itself says has not paid.

### 5. Anything else

- Another symbol: SPY without a token now gives, in red, "SPY: the service gave no chain:
  "Invalid token header. No credentials provided." Without a token it gives AAPL alone. Still
  showing AAPL." (`shots/068.png`). Clear. The symbol box still reads SPY above AAPL's screen,
  but the top line says "AAPL at $349.17", so I was not misled.
- The Table sorts by a click on a header and filters by expiry (`shots/065.png`). Sorting "sell
  at bid" for Nov 23 put my put on top in two clicks.
- The straddle "hedged with other contracts as the model chooses", the one result in the history
  that held, is still only a line in a table. I cannot see or try it.
- Still one contract at a time, at the market's bid or ask, held to expiry. No spread, no size,
  no price of my own, no exit before expiry, no commission ("no commission is taken off" is now
  stated).
- "Network" is still there, last in the row. I did not open it.
- "Start over" sits next to "Pause". I did not press it; I assume it throws the fit away, and I
  would want it further from the button I use.

## Words, numbers and colours I could not read, and my guess

- "noise": explained on Picks as "one standard error of the average gain". Clear there. But the
  noise on Hedge (0.065) and on Picks (0.014) for one trade differ, and I cannot guess why.
- "price of a day's risk" (Fit tab's last column, cut off as "price of a day'..."; Spreads plot
  titles "spread, price of a day's risk 0.017"): guess, what the market's spread pays per day of
  leftover hedging risk. Units unknown.
- "days paid for": "0.00", "0.23", "> expiry", and in the hover box "5e-05". I follow the idea
  now. "5e-05" is not a way to show a trader a number.
- "risk left 129%", "153%", "213%" on far calls: the Table explains "over 100%: the hedge adds
  risk". Understood, and it tells me the hedger is worse than nothing on those contracts, which
  are the ones the Picks tab offers to sell.
- "closure", "a chain of dealers", "floor 0.0 cents", "out after some days: floor 8.0 cents" on
  Spreads: guess, three stories for how long a dealer carries the risk before passing it on, and
  a minimum spread under each. I still got little from the plots themselves.
- "the same, bp": basis points of the forward. "bp" for a per-share option edge is unusual to me.
- "break-even" where last round said "model's value": the price at which the hedged trade makes
  nothing on average. Better word.
- "inside: both / bid / ask / neither": clear now.
- Colours: on Chain, blue is the model's bid and orange its ask. On Picks and Hedge, blue is
  "sell at bid" and orange "buy at ask". So the trade that hits the market's bid is the colour of
  the model's bid; consistent once seen, but on Hedge the legend reads "above: paths that end in
  the money / paths that end out of it / below: sell at bid / buy at ask" in one line and the top
  plot's lines are white and grey. Green is a gain. Stock tab uses purple, teal and yellow for
  other things; no clash.
- "Stock" tab (`shots/058.png`): "volatility, a year" by period (31.5%, 26.4%, 24.1%, 27.1%,
  28.0%, 27.0%, 24.2%, 25.1%) is called "the model's term structure" in the text. Found and
  understood this time. "a shock of two units down moves the next day's scale by +64%, two up by
  -6%" I read as the leverage effect. "excess kurtosis 0.5" for the first period against 4 to 5
  for the rest I cannot explain.
- "GPU: nvidia blackwell · no shader-f16": still on the first screen, still not for me.

## Better, worse, and what still stops me

Better since round 1:

- The hedge for a put is shown, with the holding now and the Black delta beside it. Last round's
  worst item is gone.
- Pause and Resume: selecting a contract no longer needs a running fit or costs the fit.
- The fit says "Still improving" and then "Settled", and says the numbers will still move.
- Picks can be clicked, carry "noise", "gain / noise" and "reports", and open with a warning.
- The Table sorts and filters; Chain is in strikes and volatility percent; the hover box splits
  the model's quote into break-evens and risk charge and gives a Black delta.
- The stock price, the age of the quotes, "none needed for AAPL", what was left out, early
  exercise and dividends: all stated on the screen.
- No negative model bid; the model says "none".
- The SPY error is a sentence.
- Tabs are in the order I use them, and the words are plainer ("worst 1 in 20", "inside",
  "break-even", "stock held").

Worse, or newly visible:

- Picks/Table and Hedge disagree on the average result of the same trade (+0.043 against -0.022)
  and on its noise (0.014 against 0.065). Last round I could not compare; now I can, and they do
  not match.
- A sold far call starts with stock sold short (-0.01 against Black +0.03).
- There is more explanatory text at the top of every tab, in small grey type, three to five lines
  each. I read it all once; it is a lot.

What still stops me from putting money on it:

- One third of the model's quotes outside the market, half in the furthest expiry, and no
  improvement with more fitting.
- A model spread a third of the market's, and a spread explanation "off by a factor of 1.57".
- The tool's own history: the picks lost out of sample, and the stock hedge was no better than
  Black-Scholes.
- Two different averages for one trade.
- Stale quotes without a token; I have not seen it on a live chain.
- Edges of one to four cents with no commission, no size and no exit before expiry.
- American options priced as European, with the affected puts left out and no dividend.
- No greeks beyond one delta; no multi-leg trades; the one promising result (hedging with other
  options) is not on the screen.

## The ten things that most got in my way, worst first

1. Picks and Table say selling my put makes +0.043 on average; the Hedge tab says -0.022 for the same trade at the same paused fit, with five times the noise (`shots/062.png`, `shots/063.png`, `shots/065.png`).
2. The fit settles at 66% of the model's quotes inside the market, 50% for January, and more fitting does not help (`shots/057.png`).
3. The model's spread is a third of the market's (0.425 against 1.319) and the tool's own account of spreads is "off by a factor of 1.57" at best (`shots/057.png`, `shots/059.png`).
4. The picks are still one to four cent sales of far wings, exactly where "risk left" is over 100% and the fit is worst, and the history under them still says they lost (`shots/060.png`, `shots/056.png`).
5. Nothing can be traded as I trade: no spreads or straddles, no size, no price of my own, no exit before expiry, no commission.
6. Only one greek, a Black delta in a title and a hover box; no gamma, vega or theta, and no table of the hedge by day.
7. A sold call is hedged from a slightly short stock position (-0.01 against Black +0.03), which I cannot explain (`shots/064.png`).
8. The pick list still changes between reports and after pausing (16, 8, then 9 picks), though "reports" and "gain / noise" now show which to ignore.
9. Quotes are a 33-hour-old close and only AAPL works without a token, so I have not seen it against a live market (`shots/053.png`, `shots/068.png`).
10. Leftover hard wording and clutter: "closure", "chain of dealers", "price of a day's risk", "days paid for: 5e-05", long grey paragraphs atop every tab, and the Network tab.
