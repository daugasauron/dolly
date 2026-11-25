# Round 6: is what the model shows realistic for AAPL? Second look

One sitting, about 25 minutes at the screen, at http://127.0.0.1:9060/deep-hedger/. AAPL at
$349.17, the close of Thu Nov 19, 208 contracts, 8 expiries from 2 to 41 business days. One fit,
settled and paused at iteration 760: "inside the market's bid and ask: 65% of the model's bids and
asks (the others out by 0.26 of a spread), 96% of its break-evens." Everything below is read from
that one paused fit. Realism only, as asked.

Not done this round: I did not open the Table or Picks, did not hover individual strikes except
one, and looked at Internals for one expiry only. "What AAPL really does" is my judgement as a
trader; the screen still shows no AAPL history to hold the model against.

Verdicts:

| item | verdict | since round 5 |
|---|---|---|
| The stock's moves | off: size and tails right, volatility reacts too hard and forgets too fast, day-skew unsettled | same model, far better shown; one of my round 5 readings was wrong |
| Smile and term structure | realistic out to the 10-delta strikes; off beyond them, on both wings | now measurable on the screen |
| The hedge | realistic | the far call now gets a hedge as the stock rises |
| The spreads | realistic across strikes; across expiries arranged, and the screen says so | unchanged |
| The fit | settles, does not close in; now says where it misses | far better shown |

Nothing completely wrong.

## 1. The stock's moves (Stock tab, `shots/137.png`): off

The table now has the days' moments and, new, the moments of the whole move to each expiry:

| period ends | day | vol, a day | a year | skewness | excess kurtosis | clustering | vol to expiry | skewness | excess kurtosis |
|---|---|---|---|---|---|---|---|---|---|
| Nov 23 | 2 | 1.95% | 31.0% | -0.62 | 0.6 | 0.21 | 32.2% | -0.92 | 1.8 |
| Nov 25 | 4 | 1.66% | 26.3% | -0.78 | 6.3 | 0.21 | 29.7% | -1.60 | 8.2 |
| Nov 30 | 7 | 1.48% | 23.5% | +0.29 | 4.4 | 0.24 | 25.6% | -1.26 | 3.6 |
| Dec 02 | 9 | 1.72% | 27.3% | +0.13 | 3.3 | 0.28 | 25.7% | -1.17 | 3.0 |
| Dec 11 | 16 | 1.77% | 28.1% | +0.30 | 5.0 | 0.33 | 25.9% | -1.03 | 2.1 |
| Dec 18 | 21 | 1.58% | 25.1% | -0.32 | 3.5 | 0.28 | 26.0% | -1.10 | 2.5 |
| Dec 31 | 30 | 1.52% | 24.2% | -0.30 | 5.7 | 0.33 | 25.6% | -1.34 | 4.0 |
| Jan 15 | 41 | 1.55% | 24.6% | -0.28 | 4.7 | 0.31 | 25.9% | -1.31 | 3.8 |

- **Size of a day: realistic.** 1.5% to 1.8%, 24% to 28% a year. The screen now explains the
  thing I tripped on: "Volatility a year counts 252 business days a year, where the Chain's and
  the Smile's Black volatility counts calendar days: over a weekend the two differ."
- **Fat tails: realistic, except the first period.** Excess kurtosis 3.3 to 6.3 for the days
  from Nov 25 on is AAPL outside earnings. The first period is 0.6 again; the screen now says
  why ("a first period of two days has few days to show fat tails with"). I accept that as a
  reason for the figure, not as realism: the model's first two days are close to normal, and the
  Smile tab shows what that costs (below).
- **Skew of the days: still off, still unsettled.** -0.62, -0.78, then +0.29, +0.13, +0.30, then
  -0.32, -0.30, -0.28. Three periods in the middle have up days bigger than down days. Round 5's
  fit had the positive ones in different periods. It should be a small negative number
  everywhere.
- **Skew of the whole move to expiry: realistic for this chain, by a different road than
  AAPL's.** -0.9 to -1.6 at every expiry. With the market's risk reversal at 5 to 6 points on a
  25% volatility, a strongly negative terminal skew is what the quotes ask for. But the model
  reaches -1.0 on Dec 11 with day-skews of +0.29, +0.13 and +0.30 on the way: all of it comes
  from volatility rising after falls, none from the days themselves. In AAPL both contribute.
- **The volatility reaction: too strong.** "After a fall of two usual days' size, the next
  day's volatility is +67%; after such a rise, -5%." Now in plain words, which is what I asked
  for. Direction and lopsidedness right; +67% after a 3.3% fall is several times what AAPL does.
  I would put it at a tenth to a quarter.
- **How long a burst lasts: too short.** "A burst of volatility is half gone in 6.5 days." Also
  now plain. AAPL's volatile spells last weeks to months.
- **Clustering figure: realistic.** 0.21 to 0.33.
- **The volatility paths: I correct my round 5 reading.** I wrote that the typical path's
  volatility sank to 0.4 to 0.5 of its start. The plot now draws the median and states it: "The
  typical path's volatility on the last day: 0.83 of the start's". So a mild drift down, not a
  halving; I had misread the crowd of thin lines. What remains off is the shape of a single
  path: up to 3.7 times the start in a day and most of the way back within two or three days,
  again and again, a saw. That is the +67% and the 6.5 days seen together. Real volatility jumps
  like that perhaps once in the period, and then stays up.
- **The fan of paths: realistic.** At 41 days the 10 lowest of the batch end about 0.60 to 0.75
  of the forward, the 10 highest about 1.20 to 1.40. Fatter than normal on both sides, more so
  below.
- **The first period's distribution** is still the odd line out on the left-hand plot: peak a
  little above zero, a hump below.

## 2. The smile and the term structure (new Smile tab, `shots/136.png`): realistic to 10 delta

The Smile tab is the table I asked for: level, risk reversal and butterfly at 25 and 10 delta,
market's range beside the model's, red where the model lies outside by more than a quarter point.

| expiry | at the money | model's | 25-delta risk reversal | model's | 25-delta butterfly | model's | 10-delta risk reversal | model's | 10-delta butterfly | model's |
|---|---|---|---|---|---|---|---|---|---|---|
| Nov 23 | 24.9 to 26.1 | 25.3 to 26.2 | 5.5 to 6.6 | **4.1 to 4.3** | 0.7 to 1.3 | **-0.0 to 0.1** | 8.5 to 9.2 | 8.5 to 9.1 | 1.6 to 1.6 | 1.2 to 1.7 |
| Nov 25 | 26.4 to 29.5 | 26.2 to 27.6 | 5.8 to 6.4 | 5.2 to 5.9 | -1.0 to 0.0 | **0.5 to 0.7** | 10.8 to 11.6 | 10.2 to 11.8 | 0.4 to 1.8 | 1.9 to 2.7 |
| Nov 30 | 22.6 to 25.2 | 22.6 to 25.4 | 4.1 to 5.8 | 4.3 to 5.4 | 0.7 to 0.9 | 0.3 to 0.6 | 8.3 to 12.6 | 8.5 to 11.2 | 0.6 to 2.8 | 1.2 to 2.6 |
| Dec 02 | 24.2 to 26.6 | 23.3 to 27.3 | 3.5 to 6.2 | 4.3 to 5.9 | -0.8 to 0.6 | -0.0 to 0.3 | 9.1 to 12.8 | 8.5 to 12.5 | -0.9 to 3.5 | 0.6 to 2.7 |
| Dec 11 | 24.5 to 26.0 | 24.6 to 25.9 | 5.2 to 6.3 | 5.4 to 5.9 | 0.5 to 0.6 | 0.4 to 0.6 | 11.5 to 13.2 | 10.6 to 11.9 | 1.8 to 2.8 | 1.7 to 2.4 |
| Dec 18 | 24.6 to 25.5 | 24.5 to 25.3 | 5.4 to 5.8 | 5.4 to 5.7 | 0.3 to 0.4 | 0.5 to 0.6 | 11.0 to 12.1 | 10.8 to 11.6 | 2.1 to 2.2 | 1.9 to 2.2 |
| Dec 31 | 23.4 to 24.6 | 23.1 to 25.3 | 5.2 to 6.2 | 4.9 to 5.7 | 0.1 to 1.2 | 0.3 to 0.5 | 11.3 to 11.6 | 9.6 to 11.7 | 1.2 to 2.3 | 1.2 to 2.2 |
| Jan 15 | 23.8 to 24.6 | 24.0 to 24.6 | 5.2 to 5.4 | 5.1 to 5.4 | 0.4 to 0.4 | 0.2 to 0.3 | 10.4 to 10.5 | 10.1 to 10.6 | 1.4 to 1.6 | 1.3 to 1.6 |

(Bold: shown red on the screen.)

- **Level and term structure: realistic.** The model's range overlaps the market's at every
  expiry. The market's own level is a little ragged (26.4 to 29.5 for Nov 25, 22.6 to 25.2 for
  Nov 30) and the model follows it down and up.
- **Slope: realistic from Nov 25 on.** Risk reversals of 5 to 6 points at 25 delta and 10 to 12
  at 10 delta, matched within the market's range in seven expiries of eight.
- **Nov 23: off.** Risk reversal 4.1 to 4.3 against 5.5 to 6.6, and no butterfly at all, -0.0 to
  0.1 against 0.7 to 1.3. The two-day smile is too flat and has no curve near the money. That is
  the first period's near-normal days (excess kurtosis 0.6) showing in prices: two days are too
  few for the volatility reaction to build a skew, and the days themselves carry none.
- **Curvature: realistic at 10 delta, a shade low at 25.** 10-delta butterflies of 1.2 to 2.7
  against the market's 0.4 to 3.5. At 25 delta the model is at the low edge in Nov 30, Dec 31
  and Jan 15 (0.2 to 0.3 against 0.4 to 0.4).
- **Beyond 10 delta: off, cheap on both wings.** The Smile tab stops at 10 delta. The Fit tab
  has the rest in one line (`shots/140.png`): "The model's middle less the market's, out of the
  money, in market spreads (above zero: the model is dear): far puts (27) -0.21, near puts (40)
  -0.06, near calls (38) +0.02, far calls (10) -0.44". So the model is right near the money and
  too cheap in both far wings, the calls most: nearly half a spread under the market's middle.
  That is my Jan 15 430 call from round 5 (18% to 20% against 21% to 24%), now as a figure. A
  model that is right to 10 delta and thin beyond it has the body of the distribution and not
  enough of the extreme days, the big rally above all.
- A caution on reading the Smile table: the market's ranges are wide where the market is wide
  (Dec 02 butterfly -0.9 to 3.5), so "not red" is a weak test there. The tight monthly expiries
  (Dec 18, Jan 15) are the real test, and the model passes those.

## 3. The hedge (Hedge, `shots/139.png`): realistic

Dec 11, 16 business days:

| sold | stock held now | Black | 1% lower | 1% higher |
|---|---|---|---|---|
| 345 call | +0.54 | +0.60 | +0.49 (Black +0.54) | +0.58 (Black about +0.66; overprinted) |
| 335 put | -0.35 | -0.25 | -0.39 (Black -0.30) | -0.30 (Black -0.21) |
| 390 call | +0.00 | +0.02 | +0.00 (Black +0.01) | +0.02 (Black +0.03) |

- **Against Black: realistic in direction; the put leans far.** Six deltas under Black on the
  call is what I would do. Ten deltas more short than Black on the put is the +67% reaction
  again: if a fall really lifted volatility that much, that hedge would be right.
- **As the stock moves: realistic.** About 5 deltas per 1% on both, against Black's 5 to 6.
- **As expiry nears: realistic.** Paths end at 1 or 0, -1 or 0, swinging hardest near the strike
  in the last days.
- **The far call: better.** Round 5 had -0.00 and no response. Now +0.00, and +0.02 with the
  stock 1% higher. Still nothing at the start where Black holds two shares, but it picks the
  hedge up as the stock approaches, and the text says so: "it starts those options unhedged and
  takes stock as a path nears the strike." Small in shares; I would still hold the two.
- **Screen fault, still there:** with three contracts side by side the "1% lower ... 1% higher
  ... risk left" lines overprint each other. The call's Black figure for 1% higher and all three
  "risk left" figures cannot be read.

### The screen on greeks: does the explanation make sense to a trader?

The Hedge tab now says: "There is no vega or theta: the model has no volatility to move, only
paths", and under "more": "No vega or theta: this model has none. It has no volatility parameter
to move and no clock apart from its paths ... What takes the place of vega is what the stock hedge
cannot remove ... read it as risk left, as the worst 1 in 20, and on the Hedge tab as the
histogram's width. ... What takes the place of theta is that every path runs day by day to expiry;
to see what time is worth, compare the same strike at the next expiry".

Half of it makes sense.

- That there is no single volatility number to bump: understood, and honest.
- "Risk left" in place of vega: no. Vega is not the risk I cannot hedge; it is the risk I hedge
  with another option. What I need from it is how much the price moves if the market's volatility
  moves a point, so that I can set one option against another. "Risk left 27%" mixes gap risk,
  rehedging error and volatility risk and tells me none of them separately. The Stock tab itself
  speaks of "the starting volatility" and plots volatility by path from "start: 1": to a trader
  that is a volatility that could be moved.
- "Compare the same strike at the next expiry" in place of theta: no. That is a calendar spread,
  not decay. What an option is worth tomorrow with the stock unchanged is a plain question, and a
  model that runs "day by day to expiry" has an answer to it.
- So: the explanation tells me truthfully why the numbers are not on the screen. It does not
  persuade me that they do not exist. For judging realism I would still want them, because the
  model's vega against Black's is one more check on the smile, and its one-day decay against
  Black's is a check on how it spends its volatility over time.

## 4. The spreads (Fit tab, Internals for Dec 11): realistic across strikes; arranged across expiries

- **Across strikes: realistic.** Unchanged from round 5: widest at the money, narrowing to the
  wings. On Internals for Dec 11 (`shots/141.png`) the model's line peaks near 0.45 at the
  forward and falls to about 0.25 at the 300 put and 0.10 at the 390 call, through the middle of
  the market's circles.
- **Strike by strike: off by a factor of 1.6.** "a chain of dealers: floor 0.0 cents, off by a
  factor of 1.60 (the nearest)". The market's spreads are lumpy at the close and the model's are
  smooth; I hold the model's shape to be the more believable of the two, so this figure does not
  worry me.
- **Across expiries: arranged, and now said in the tab's first lines.** "Out of the money (OTM)
  the model's spread is set at each report to match the market's in size, so the match is
  arranged, not found". 0.374 against 0.370 overall is therefore no evidence. The two shortest
  expiries still come out narrow, 0.076 against 0.132 and 0.177 against 0.258.
- **In the money:** 2.488 against 0.338, said plainly. As in round 5 I think the model is the
  realistic side there.

## 5. The fit (Fit, `shots/140.png`): settles, does not close in, now says where

- **Settles:** by about iteration 100. Flat to 740.
- **Closing in:** no. 65% inside, out by 0.26 of a spread; by expiry 71%, 73%, 73%, 63%, 73%,
  60%, 52%, 58%. The same as rounds 3, 4 and 5 within a few points. The loss saws between 0.18
  and 0.67.
- **Now it says which way it is out,** which it did not before: far puts -0.21, near puts
  -0.06, near calls +0.02, far calls -0.44 of a spread. One line, and the most useful one on the
  tab.
- **The forward.** New column: the model's own forward beside the market's, with the gap: +0.12,
  +0.05, +0.14, +0.16, +0.04, +0.09, +0.16, +0.09. The text: "the model's mean is not held to the
  quotes' forward: it is fitted with everything else, and where it is off, every call of the
  expiry is that much dear and every put that much cheap". This is my round 5 parity finding,
  confirmed and measured. It is off: eight expiries, eight gaps on the same side, 4 to 16 cents.
  A stock's forward is not something a model should have an opinion on; the market fixes it by
  parity to the cent. And a model forward that is always high makes puts cheap, in a market
  where the fit is already short of far puts.

## Does the screen now give me what I need to judge realism myself?

Largely yes. Of the things I asked for in round 5:

| asked for | now on the screen |
|---|---|
| Level, risk reversal and butterfly, model beside market, by expiry | yes, the Smile tab, with 10 delta as well |
| The volatility reaction and persistence in plain words | yes: "+67% ... -5%", "half gone in 6.5 days" |
| The scale plot not cut off, and the typical path | yes: full scale to 3.71, median drawn, "0.83 of the start's" |
| The miss by region, with a sign | yes: far puts, near puts, near calls, far calls |
| The model's forward beside the market's | yes, with the gap |
| Moments of the whole move to expiry | yes, three new columns |
| The day-count difference between Stock and Chain | explained |

Still missing:

- **AAPL itself.** Every figure on the Stock tab is the model's. Nothing shows AAPL's own daily
  volatility, skewness, kurtosis, clustering, or how its volatility has in fact behaved after a
  3% fall. Without it "realistic" rests on the reader's memory, as it does in this report.
- **The moments the market's smile implies**, beside the model's "vol to expiry, skewness,
  excess kurtosis". The words say "what a density drawn from the expiry's smile would have",
  and I could not tell whether the three columns are the model's paths or the market's smile.
  If they are the model's, the market's are missing; if the market's, the model's are.
- **A picture of where the paths end** at an expiry, against what the option prices imply.
- **The wings beyond 10 delta** on the Smile tab; only the Fit tab's one line covers them.
- **The biggest single days** among the paths: the largest fall and rise, and how many days
  beyond 5%.
- **Skew and kurtosis across several fits.** They differ from fit to fit and the screen shows one.
- **Vega and one-day decay** against Black's, for the reasons above.
- **The spread's term structure with one charge for all expiries.**
- The three-contract Hedge view with its top lines readable.

## Better and worse since round 5

Better:

- The Smile tab: I can judge level, slope and curvature in a minute, and the red figures point
  at the right places.
- The Stock tab says its two strongest assumptions in a trader's words and draws the typical
  path; it corrected a misreading of mine.
- The Fit tab gives the miss by region with a sign, and the model's forward with its gap.
- The far call is hedged as the stock rises.
- The absence of vega and theta is stated, not left for me to notice.

Worse, or no better:

- The model's behaviour is where it was: +67%, 6.5 days, day-skew changing sign, 65% inside.
  Round 5's first three items stand; what changed is that I can now read them off the screen.
- The forward gap is one-sided in all eight expiries; visible now, and not good.
- The Hedge tab's "more" has grown to nine lines of small type, and the plots' top lines still
  overprint with three contracts.
- The greeks explanation gives substitutes that are not substitutes.

## The ten things that look least realistic, worst first

1. "After a fall of two usual days' size, the next day's volatility is +67%": right direction, several times too strong for AAPL, and the model's whole skew rests on it (`shots/137.png`).
2. "A burst of volatility is half gone in 6.5 days": AAPL's last weeks to months. Together with item 1 it makes single paths saw between 1 and 3.7 times the starting volatility within days.
3. The skew of a day's move changes sign by period (-0.62, -0.78, +0.29, +0.13, +0.30, -0.32, -0.30, -0.28) and between fits; the terminal skew of -1.0 to -1.6 is built without it.
4. Both far wings are too cheap, "far puts -0.21 ... far calls -0.44" of a spread: the model is right to 10 delta and short of extreme days beyond, rallies most (`shots/140.png`).
5. The model's forward is above the market's in all eight expiries, by +0.04 to +0.16; a forward should match parity to the cent.
6. The two-day expiry: day kurtosis 0.6, risk reversal 4.1 to 4.3 against 5.5 to 6.6, butterfly -0.0 to 0.1 against 0.7 to 1.3. Too flat and no curve (`shots/136.png`).
7. The fit stops closing in at about iteration 100: 65% inside, 52% to 60% for the three longest expiries, unchanged over four sessions.
8. "No vega or theta: this model has none", with "risk left" and "the next expiry" offered in their place; neither does the job of the greek it replaces (`shots/139.png`).
9. Spreads across expiries are arranged to the market, so untested, and the two shortest come out at about 60% of the market's width.
10. The 335 put is hedged ten deltas beyond Black (-0.35 against -0.25) and the far call starts with no stock at all (+0.00 against +0.02).
