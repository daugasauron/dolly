# Round 5: is what the model shows realistic for AAPL?

One sitting, about 30 minutes at the screen, at http://127.0.0.1:9060/deep-hedger/. AAPL at
$349.17, the close of Thu Nov 19, 208 contracts, 8 expiries from 2 to 41 business days. One fit,
left to settle and paused at iteration 740: "inside the market's bid and ask: 65% of the model's
bids and asks (the others out by 0.27 of a spread), 95% of its break-evens." Everything below is
read from that paused fit. I judge realism only, as asked; nothing here is about trading it.

I did not open Internals this round; what I say about spreads comes from the Table and the Fit tab.
I checked three of the eight expiries strike by strike (Nov 23, Dec 11, Jan 15) and the rest only
from the overview.

Verdicts in one line each:

| item | verdict |
|---|---|
| The stock's moves | off: size right, the way volatility moves is not AAPL's, skew of the days is unsettled |
| Smile and term structure | realistic near the money and on the put side; off on the far call wing |
| The hedge | realistic, with one thing no trader would do (nothing against far calls) |
| The spreads | realistic in shape across strikes; across expiries they are copied from the market, so untested |
| The fit | settles early and then stops closing in |

Nothing I saw was completely wrong.

## 1. The stock's moves (Stock tab, `shots/106.png`, `shots/123.png`): off

The table, by period:

| period ends | day | volatility, a day | a year | skewness | excess kurtosis | size with the day before's |
|---|---|---|---|---|---|---|
| Nov 23 | 2 | 2.01% | 31.9% | -0.60 | 0.6 | 0.22 |
| Nov 25 | 4 | 1.69% | 26.8% | -0.23 | 2.0 | 0.17 |
| Nov 30 | 7 | 1.49% | 23.6% | -0.24 | 3.7 | 0.20 |
| Dec 02 | 9 | 1.68% | 26.7% | +0.24 | 2.3 | 0.20 |
| Dec 11 | 16 | 1.68% | 26.6% | +0.01 | 3.4 | 0.28 |
| Dec 18 | 21 | 1.65% | 26.2% | +0.28 | 4.2 | 0.28 |
| Dec 31 | 30 | 1.54% | 24.5% | -0.12 | 4.5 | 0.29 |
| Jan 15 | 41 | 1.63% | 25.8% | -0.13 | 3.4 | 0.31 |

- **Size of a day's move: realistic.** 1.5% to 1.7% a day, 24% to 27% a year, is AAPL in an
  ordinary month. The first two days at 2.01% look high, but the market's own at-the-money
  straddle for Nov 23 says the same, so the model is following the quotes there.
- **Fat tails: about right after the first week, thin in the first period.** Excess kurtosis of
  2 to 4.5 is the range I would give AAPL's days outside earnings. 0.6 for the first two days is
  nearly a normal distribution; AAPL's next two days are not more normal than its next two
  months. In my earlier sessions the first period read 0.4 and 0.5, so this is steady, not luck.
- **Skew of the days: off, and unsettled.** I expect down days a little bigger than up days in
  every period: a small negative number throughout. The screen has -0.60, then -0.23, -0.24, then
  +0.24, +0.01, +0.28, then -0.12, -0.13. Positive skew in the two December periods says up days
  are the bigger ones there, against a market smile that slopes down in those same expiries. In
  my round 4 session the same column read -0.56, -0.82, -0.56, +0.15, +0.08, -0.30, +0.31, -0.09:
  the signs move from fit to fit. The model has not decided this from the quotes.
- **Where the smile's slope comes from instead: the volatility reaction, which is too strong.**
  Under "more": "a shock of two units down moves the next day's scale by +60%, two up by -7%".
  The direction and the lopsidedness are right; that is how AAPL behaves. The size is not. A
  two-standard-deviation down day in AAPL (about 3.3%) lifts the next day's expected move by
  perhaps a tenth to a quarter, not by 60%. The model is getting its put skew almost entirely
  from this one lever, which is why the day-skew above can wander.
- **Clustering: half right.** "size with the day before's" of 0.17 to 0.31 is a realistic link
  between one day's size and the next. But "its logarithm keeps 0.90 of itself a day" means a
  volatility burst is half gone in about a week. In AAPL a volatile spell lasts weeks to months;
  I would expect something nearer 0.97 to 0.99 a day.
- **The scale plot (right-hand panel): not what volatility looks like.** All paths start near
  0.9; the bulk sinks to about 0.4 to 0.5 by day 41 while the "10 lowest" paths shoot to 4 and
  beyond (the plot is cut off at 4.48) and fall back within a day or two, as a saw. So the
  typical path gets steadily quieter, to about half its starting volatility in two months, and the
  yearly figure is held up by a few paths at nine times the typical day. Real volatility rises in
  a day and decays over weeks; it does not spike ninefold and return the next day, and a quiet
  AAPL does not halve its volatility again.
- **The spread of paths to each expiry: realistic on the downside, a little thin above against
  the market.** At 41 days the 10 lowest of 1024 paths end between about 0.60 and 0.78 of the
  forward, the 10 highest between about 1.20 and 1.37. For 26% a year a normal 1-in-100 would be
  about 0.78 and 1.27, so both tails are fatter than normal, the lower more so. That is the right
  picture. Against the market, though, the far upside is short: see the 430 call below.
- **The density plot (left panel).** Seven of the eight lines lie on each other: a sharp peak and
  wide shoulders, as a fat-tailed day should look. The darkest line, the first period, is a
  different animal: its peak sits to the right of zero (about +1%) with a hump on the left. A
  two-day distribution with its mode a point above zero and a lump below is not a view anyone
  holds of AAPL into a weekend; it looks like the fit using that period as a free hand to hit the
  nearest expiry's quotes.
- **Mean of a day**, -2.5 to +0.8 bp: nothing in it. Fine.

One thing a trader will trip on: "volatility, a year" here (31.9% for Nov 23) is not comparable
with the Chain's implied volatility for the same expiry (about 25.7% at the money). Both are the
same two days; one counts business days and the other calendar days. Nothing says so.

## 2. The smile and the term structure (Chain): realistic, off on the far call wing

At the money, model against market, from the hover boxes:

| contract | market volatility | model volatility | picture |
|---|---|---|---|
| Nov 23 350 call | 24.8% to 26.1% | 25.3% to 26.2% | `shots/112.png` |
| Dec 11 345 call | 25.3% to 28.2% | 26.1% to 27.5% | `shots/119.png` |
| Jan 15 350 call | 24.2% to 25.1% | 24.4% to 25.1% | `shots/116.png` |

- **Level and term structure: realistic.** The model sits inside the market at the money in all
  three, and the term structure is the market's: flat at about 25%, a touch higher in mid
  December.
- **Put side, slope: realistic.** Jan 15 285 put, 19% out of the money: market 33.5% to 33.9%,
  model 33.0% to 34.2% (`shots/118.png`). Nine points of skew over that distance, matched. In
  every expiry I looked at the model's two lines run down through the market's bars on the put
  side with the right slope (`shots/108.png`, `shots/110.png`, `shots/111.png`).
- **Far call wing: off.** Jan 15 430 call: market 20.6% to 24.4%, model 18.2% to 19.7%
  (`shots/117.png`); in price, market 0.07 / 0.25 against model 0.021 / 0.046. Nov 23 365 call:
  market 22.6% to 23.3%, model 21.8% to 23.1% (`shots/115.png`), just hanging on. The market's
  smile turns up beyond about 8% out of the money; the model's keeps sloping down and only
  flattens. So the model has a skew and not a smile. That is the miss a real model with one
  volatility lever makes, the leverage effect with too little upside tail, and it matches the
  Stock tab: all skew from the down-shock reaction, no rallies.
- **Shape: too straight.** The model's lines are close to straight in strike from the far puts
  to the forward. The market's put bars curve a little, steeper far out. A small miss.
- **In the money, the model's put and call do not quite agree.** Nov 23 365: the call's model
  volatility is 21.8% to 23.1%, the put's is "none to 16.6%" (`shots/114.png`, `shots/115.png`).
  The put's break-evens are 15.489 / 15.522; from the call's break-even (0.107) and the forward
  ($349.46, discount 0.9992) parity puts the put at about 15.63. The model's put is 11 cents
  under its own call. For Dec 11 I checked four strikes on the Table (`shots/121.png`): at 300,
  370, 375 and 385 the model's call-less-put is 8 to 9 cents away from parity at the market's
  forward, always in the direction of a model forward that much higher. So the model keeps
  parity with itself but around a forward 8 to 12 cents above the one the quotes imply. On far
  options worth a dime that is the whole price, and it is why the in-the-money put lines on the
  Chain dive to the floor of the plot while the calls at the same strikes do not.

## 3. The hedge (Hedge, `shots/120.png`): realistic, with one exception

Three Dec 11 contracts, 16 business days:

| sold | stock held now | Black delta | were the stock 1% lower |
|---|---|---|---|
| 345 call | +0.52 | +0.60 | +0.47 (Black +0.54) |
| 335 put | -0.34 | -0.25 | -0.39 (Black -0.30) |
| 390 call | -0.00 | +0.02 | -0.00 (Black +0.01) |

- **Against Black: realistic in direction, a little large.** Less stock than Black against a
  call, more short stock than Black against a put: that is what a trader who believes volatility
  rises when the stock falls does, and I do it myself. I would shade by 3 to 6 deltas on a
  three-week option; the model shades by 8 to 9. That is the 60% volatility reaction of the Stock
  tab showing up in the hedge.
- **As the stock moves: realistic.** A 1% fall moves the call's hedge from +0.52 to +0.47 and
  Black's from +0.60 to +0.54; the put's from -0.34 to -0.39 and Black's from -0.25 to -0.30.
  The model's gamma is Black's, within a hundredth.
- **As expiry nears: realistic.** On the twelve paths the holdings fan out from the start and
  end at 1 or 0 for the call, 0 or -1 for the put, with the paths near the strike swinging by
  0.3 to 0.5 in a day in the last week. That is pin risk as I know it.
- **The result of the hedged trade: realistic.** Selling the 345 call at the 11.40 bid averages
  -0.506 and buying at the 12.35 ask -0.482: each side loses about half the 0.95 spread. Risk
  left 26% for 16 daily rehedges is about what daily hedging leaves.
- **What would never happen: no hedge against the far call.** The 390 call sold is held at
  -0.00 and stays at -0.00 one percent down and +0.01 one percent up, with "risk left 59%" on the
  Table. A trader short a two-delta call holds two shares, not none, and certainly not a hair
  short. The screen says so itself under "more" ("it leaves those options unhedged"). It is
  small in shares and wrong in kind.
- A screen fault while judging: with three contracts side by side, the "were the stock 1% lower
  ... 1% higher" lines run into each other and the "1% higher" figures cannot be read.

## 4. The spreads (Table and Fit): realistic across strikes; across expiries, untested

Dec 11, model spread against market spread, out of the money and near it (`shots/121.png`):

| contract | market | model |
|---|---|---|
| 345 call | 0.95 | 0.47 |
| 355 call | 0.55 | 0.44 |
| 360 call | 0.40 | 0.40 |
| 370 call | 0.19 | 0.29 |
| 375 call | 0.27 | 0.23 |
| 385 call | 0.12 | 0.13 |
| 390 call | 0.05 | 0.10 |
| 350 put | 0.50 | 0.46 |
| 340 put | 0.40 | 0.45 |
| 335 put | 0.50 | 0.43 |
| 325 put | 0.37 | 0.37 |
| 315 put | 0.40 | 0.30 |
| 310 put | 0.22 | 0.28 |
| 300 put | 0.26 | 0.22 |

- **Shape across strikes: realistic.** Widest at the money (about 0.45), narrowing smoothly to
  0.10 to 0.20 in the wings. That is the shape of a market maker's spread when it is driven by
  the risk of the hedge. The market's own column is lumpier (0.19 then 0.27, 0.40 then 0.22),
  which is ticks and who happened to be quoting at the close; the model is the smoother of the
  two and within a dime of the market at most strikes.
- **Too wide at the very far wings.** 390 call: market 0.05 wide, model 0.10. Where an option is
  worth a dime the market quotes a nickel wide and the model twice that.
- **In the money: narrower than the market, and I think the model is the realistic one.** Dec 11
  300 call: market 49.05 / 52.30, model 50.537 / 50.790, a spread of 0.25, which is the spread of
  the 300 put at the same strike (0.22). That is what parity says a deep call's spread should be.
  The market's 3.25 is a closing quote nobody stands behind. The Fit tab's "spread, ITM 2.488,
  model's 0.336" is therefore not a fault of the model in my book.
- **Across expiries: copied, so I cannot call it realistic or not.** Fit tab
  (`shots/107.png`), out-of-the-money spread, market then model: 0.132 / 0.077, 0.258 / 0.175,
  0.449 / 0.465, 0.618 / 0.684, 0.319 / 0.314, 0.195 / 0.206, 0.698 / 0.724, 0.254 / 0.241. The
  market's pattern is the real one: the monthly expiries (Dec 18, Jan 15) are tight, the odd
  weeklies (Dec 02, Dec 31) three times as wide. That is liquidity, not hedging risk. The model
  matches it only because, as the screen said last round, its charge is set from the market's
  spreads one number an expiry. A model of hedging cost left to itself would give spreads that
  grow steadily with time to expiry. I have not seen what this model's spreads are when left to
  itself, so its term structure of spreads is untested.
- **Shortest expiries: too narrow.** Nov 23 and Nov 25, model 0.077 and 0.175 against 0.132 and
  0.258. With two and four days left, gap and pin risk are what a market maker charges for, and
  the model charges about 60% of the market.

## 5. The fit (Fit, `shots/107.png`): settles, then stops closing in

- **It settles: yes.** The bright line, the share of the model's bids and asks inside the
  market, is at its level by about iteration 100 and flat to 720. The break-evens line likewise,
  at about 95%.
- **Is it getting closer: no, not after the first hundred iterations.** 65% inside, "outside by
  0.27" of a spread, the same within a point or two at iteration 100 and at 740, and the same
  again in each of my last three sessions (66%, 67%, 65%). The loss falls from 2.46 to about 0.3
  in the first hundred iterations and then saws between 0.18 and 0.67 with no slope.
- **Where it stays away:** inside by expiry 73%, 75%, 73%, 65%, 73%, 62%, 46%, 54%. The two
  longest are the worst, and "outside by" is largest there too (0.38 for Dec 18, 0.41 for Jan
  15). The break-evens tell the same: 85% for Nov 23, 88% for Dec 18, 90% for Jan 15, 100%
  between. So the model has trouble at both ends of its term: the first two days and the
  monthlies beyond a month.
- **Do the figures tell me whether it is closing in:** partly. "inside" and "outside by" are the
  right pair and I can read them. What they cannot tell me is which way it is out. From the
  Chain I know: the far calls are too cheap, the shortest spreads too narrow. The Fit tab shows
  none of that; a miss on the call wing and a miss on the put wing count the same.

## What I would want on the screen to judge realism better

- AAPL's own history beside the model on the Stock tab: its daily volatility, skewness, kurtosis
  and day-to-day clustering over the last year or two, in the same columns.
- The reaction to a down day and the 0.90 a day as plain statements I can check: "after a 3%
  fall, tomorrow's expected move is X%" and "a burst is half gone in N days", again with AAPL's
  own figures beside them.
- A histogram of where the paths end at each expiry, with the distribution the market's option
  prices imply drawn over it. That is the one picture that would show the missing upside tail.
- The scale plot not cut off at 4.48, and the share of paths above, say, twice the starting
  scale on each day.
- The largest one-day fall and rise among all the paths, and how many days beyond 5% in 1024
  paths of 41 days.
- On the Chain, the model's and the market's middle volatility as two plain lines per expiry,
  and the three numbers a trader quotes a smile by: at the money, the 25-delta put less the
  25-delta call, and the two wings' average less the middle. Model and market, by expiry, in one
  small table.
- The miss by region on the Fit tab: far puts, near puts, near calls, far calls, with a sign
  (model dear or cheap).
- The model's own forward next to the market's for each expiry, as used in its prices.
- The model's spreads with the charge held at one number for all expiries, to see what a pure
  hedging-cost term structure of spreads looks like against the market's.
- On the Hedge tab, the model's delta less Black's across all strikes of one expiry, as one line.
- Skewness and kurtosis averaged over several fits, or their range, since they move between fits.

## The ten things that look least realistic, worst first

1. The volatility paths: the typical path's scale sinks from about 0.9 to 0.4 to 0.5 over 41 days while a few spike beyond 4.48 and drop back within a day or two; real volatility jumps and then decays over weeks (`shots/123.png`).
2. "a shock of two units down moves the next day's scale by +60%": the direction is AAPL's, the size is several times too large, and the whole put skew rests on it.
3. The skew of a day's move changes sign by period (-0.60, -0.23, -0.24, +0.24, +0.01, +0.28, -0.12, -0.13) and from fit to fit; it should be a small negative number throughout.
4. No upside wing: Jan 15 430 call at 18.2% to 19.7% against the market's 20.6% to 24.4%, 0.02 / 0.05 against 0.07 / 0.25; the model draws a skew where the market has a smile (`shots/117.png`).
5. "its logarithm keeps 0.90 of itself a day": a volatility burst half gone in a week, where AAPL's last weeks to months.
6. The first period is a different distribution from all the rest: excess kurtosis 0.6 against 2 to 4.5, and a density with its peak near +1% and a hump below zero (`shots/106.png`).
7. The fit stops closing in at about iteration 100: 65% inside, 46% and 54% for the two longest expiries, the same in three sessions (`shots/107.png`).
8. The model's prices sit around a forward 8 to 12 cents above the quotes' forward: Nov 23 365 put 11 cents under parity with its own call, Dec 11 strikes 8 to 9 cents (`shots/114.png`, `shots/121.png`).
9. Spreads across expiries are taken from the market, one number an expiry, so their term structure is untested; and the two shortest expiries come out at about 60% of the market's width (0.077 against 0.132).
10. A sold far call is not hedged at all (Dec 11 390 call: -0.00 against Black +0.02, unchanged for a 1% move), and at-the-money hedges lean 8 to 9 deltas from Black where I would lean 3 to 6 (`shots/120.png`).
