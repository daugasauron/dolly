# Round 8: is what the model shows realistic for AAPL? Fourth look

One sitting at http://127.0.0.1:9060/deep-hedger/. AAPL at $349.17, the close of Thu Nov 19, 208
contracts, 8 expiries from 2 to 41 business days.

## Which readings count

The session was disturbed, so to be exact about what I read and when:

- My first `open` failed ("Unit dh-trader-ui.service already exists"), yet the two clicks that
  followed it in the same line answered "clicked": one at "Load quotes" and one at "Fit". No
  window of mine was open then, so those two clicks went somewhere else. If another tester had
  a fit stopped or restarted at that moment, that was probably me.
- I then opened properly, loaded quotes and pressed Fit. When I next looked, the fit was not
  running and the screen was back at "Fit gives the model's prices." (`shots/154.png`): the stray
  "Load quotes" the integrator warned about. I read nothing from that state.
- By the next picture a fit had started afresh, at "the first prices come with the first report,
  after 20 iterations" (`shots/157.png`). I did not press Fit for that restart myself.
- I left that fit alone for a little over five minutes, to iteration 900, "Still improving"
  (`shots/158.png`), and paused it at iteration 940: "inside the market's bid and ask: 67% of the
  model's bids and asks (the others out by 0.29 of a spread), 95% of its break-evens."

**Every figure in this report is from that one fit, after the restart, paused at iteration 940**
(`shots/159.png` to `shots/164.png`). Nothing from before the restart is used.

Not done: Table, Picks and Internals were not opened. Spreads are judged from the Fit tab alone.
The status still said "Still improving" when I paused, where earlier rounds said "Settled"; the
inside share had been flat for several hundred iterations by then.

Verdicts:

| item | verdict | since round 7 |
|---|---|---|
| The stock's moves | off, but closer: a day's shape is believable again and the days' tails are back in history's range; no reaction to rallies; a day is now a plain bell with no surprises of its own; the worst paths fall too far too fast | the two things I flagged are fixed |
| Smile and term structure | realistic to 10 delta; far wings still cheap | far wings slightly less cheap |
| The hedge | realistic | unchanged |
| The spreads | arranged across expiries, as the screen says | unchanged |
| The fit | does not close in | unchanged |

## 1. The stock's moves, against AAPL's history (Stock tab, `shots/159.png`)

| period ends | day | vol, a day | a year | skewness | excess kurtosis | clustering | vol to expiry | skewness | excess kurtosis |
|---|---|---|---|---|---|---|---|---|---|
| Nov 23 | 2 | 2.02% | 32.1% | -0.71 | 1.4 | 0.19 | 31.4% | -0.94 | 2.4 |
| Nov 25 | 4 | 1.66% | 26.4% | -0.74 | 2.6 | 0.20 | 29.8% | -1.10 | 3.2 |
| Nov 30 | 7 | 1.44% | 22.8% | -0.37 | 2.2 | 0.20 | 27.1% | -1.29 | 4.3 |
| Dec 02 | 9 | 1.72% | 27.2% | 0.00 | 2.9 | 0.29 | 27.6% | -1.35 | 4.7 |
| Dec 11 | 16 | 1.62% | 25.7% | +0.17 | 4.0 | 0.29 | 26.2% | -1.61 | 6.7 |
| Dec 18 | 21 | 1.55% | 24.6% | +0.15 | 2.9 | 0.26 | 25.7% | -1.59 | 6.5 |
| Dec 31 | 30 | 1.47% | 23.4% | +0.03 | 3.2 | 0.27 | 24.5% | -1.35 | 4.6 |
| Jan 15 | 41 | 1.59% | 25.3% | -0.13 | 3.6 | 0.28 | 25.1% | -1.10 | 2.5 |
| AAPL itself, since Nov 24 2025 | 250 days | 1.57% | 25.0% | -0.47 | 3.4 | 0.09 | | | |
| AAPL itself, since Nov 22 2024 | 500 days | 1.82% | 28.9% | +0.30 | 10.0 | 0.28 | | | |

The model in words: "After a fall of two usual days' size, the next day's volatility is +41%;
after such a rise, -2%. A burst of volatility is half gone in 12.3 days. The typical path's
volatility on the last day: 0.95 of the start's". The stock, unchanged from round 7: after a fall
of more than two usual days "+54% ... +37% five days later and +53% twenty days later; after such
a rise (151 days) +48%, +43% and +12%."

### One day's distribution: the needles are gone; it is now a bell

- **The shape: believable, and too plain.** Round 7's two needles either side of zero are gone.
  Every period's line is now a single smooth hump, rounded on top, peak about 27 to 32 on a scale
  that reads 31.8. A normal curve with a 1.25% standard deviation peaks at 32, so this is, to
  the eye, a normal distribution. Round 6's lines had a sharp peak of 52 and wide shoulders,
  which is what a stock's day looks like: many small days, a few large. So: no longer wrong; now
  the textbook's day and not AAPL's.
- **The screen's explanation, and whether it holds.** New text: "Option quotes say little about
  the shape of one day: many shapes give the same prices. Of those, the fit takes the one nearest
  the bell curve it starts from, so the left plot is flatter on top than a stock's day and its
  fat tails come mostly from the volatility's bursts."
  - It holds for the expiries of three weeks and more. A 41-day smile cannot tell a sharp-peaked
    day from a bell; forty of either add up to much the same.
  - It does not hold for the two-day and four-day expiries. There the smile is very nearly the
    shape of a day, and the market's two-day smile has curvature the model lacks (below). Those
    quotes do say something about a day, and what they say is "not a bell".
  - And it concedes the point that matters for realism: in this model a quiet path cannot have a
    big day. A large move needs volatility to have risen first. AAPL gaps 4% on news out of a
    dead calm. That missing kind of day is what the far wings are short of.
  - As an explanation of why the plot looks as it does: honest and clear. As a reason to think
    the model's day is AAPL's day: it does not claim that, and I would not.

### The tails of the days: back in the stock's range

- **Realistic against the calmer year, short of the wilder one.** Excess kurtosis 1.4, 2.6,
  2.2, 2.9, 4.0, 2.9, 3.2, 3.6 against the stock's 3.4 over one year and 10.0 over two. Round 7
  had 1.5 falling to -0.2; the thinning with time is gone and the later periods now sit at
  history's one-year figure. The first week (1.4 to 2.6) is still under it.
- Since the day itself is a bell, these tails are all the work of volatility changing from day
  to day. The number is right; the road to it is not AAPL's, as above.
- By the screen's own reasoning ("fatter tails than history's are usual" for a model fitted to
  options), the model should sit above 3.4, not at it.

### The rest

- **Size of a day: realistic.** 1.44% to 2.02% against 1.57% and 1.82%.
- **Skew of a day: realistic.** -0.71, -0.74, -0.37, then 0.00, +0.17, +0.15, +0.03, -0.13,
  against the stock's -0.47 and +0.30. Negative where the smile is steepest, near nothing after.
- **Reaction to a fall: realistic in size, short in duration.** +41% against the stock's +54%
  the next day. Half gone in 12.3 days (15.2 last round, 6.5 before that), where the stock is
  still +53% twenty days on. It has moved back a little the wrong way.
- **Reaction to a rise: off, unchanged.** -2% against the stock's +48% the next day and +43%
  five days later. Still the largest plain disagreement with the history on the screen.
- **Clustering: realistic.** 0.19 to 0.29 against 0.09 and 0.28; round 7's stray 0.43 is gone.
- **Volatility paths: realistic.** Bursts to about 2.7 times the start that take a couple of
  weeks to fade; the median flat at 0.95.
- **The fan of paths: off on the downside.** Several of "the 10 lowest of the batch" are down at
  0.65 to 0.70 of the forward within the first eight to ten business days, and lie along the
  bottom edge of the plot (0.6) from there on. That is a fall of 30% or more in two weeks for
  about one path in a hundred. I do not know of two weeks like that in AAPL outside a market
  crash; one in a hundred is too often. Round 7's lowest paths went down gradually over the 41
  days. The upside, 1.20 to 1.37 at 41 days, is as before.
- **The move to expiry.** Skewness -0.94 to -1.61, excess kurtosis 2.4 to 6.7, both peaking in
  mid December and falling off again by January (-1.10, 2.5). A hump in terminal skew at three
  to four weeks with less on either side is not a shape I would expect; the market's risk
  reversals on the Smile tab are flat across those expiries.

## 2. The smile and the term structure (Smile, `shots/160.png`; Chain hovers, `shots/162.png`, `shots/163.png`)

| expiry | at the money | model's | 25-delta risk reversal | model's | 25-delta butterfly | model's | 10-delta risk reversal | model's | 10-delta butterfly | model's |
|---|---|---|---|---|---|---|---|---|---|---|
| Nov 23 | 24.9 to 26.1 | 25.0 to 25.9 | 5.5 to 6.6 | **4.6 to 4.8** | 0.7 to 1.3 | 0.5 to 0.5 | 8.5 to 9.2 | 8.3 to 8.9 | 1.6 to 1.6 | 1.4 to 1.7 |
| Nov 25 | 26.4 to 29.5 | 26.4 to 27.8 | 5.5 to 6.4 | 5.1 to 5.7 | -1.0 to 0.0 | **0.5 to 0.6** | 10.8 to 11.6 | 10.1 to 11.7 | 0.4 to 1.8 | 1.8 to 2.7 |
| Nov 30 | 22.6 to 25.2 | 22.8 to 25.5 | 4.1 to 5.8 | 4.3 to 5.4 | 0.7 to 0.9 | 0.3 to 0.6 | 8.3 to 12.6 | 8.5 to 11.2 | 0.6 to 2.8 | 1.2 to 2.6 |
| Dec 02 | 24.2 to 26.6 | 23.3 to 27.2 | 3.5 to 6.2 | 4.3 to 6.0 | -0.8 to 0.6 | 0.3 to 0.7 | 9.1 to 12.8 | 8.3 to 12.3 | -0.9 to 3.5 | 1.0 to 2.9 |
| Dec 11 | 24.5 to 26.0 | 24.7 to 26.1 | 5.2 to 6.3 | 5.3 to 5.9 | 0.5 to 0.6 | 0.4 to 0.5 | 11.5 to 13.2 | 10.3 to 11.8 | 1.8 to 2.8 | 1.6 to 2.3 |
| Dec 18 | 24.6 to 25.5 | 24.7 to 25.5 | 5.4 to 5.8 | 5.5 to 5.8 | 0.3 to 0.4 | 0.4 to 0.5 | 11.0 to 12.1 | 10.7 to 11.5 | 2.1 to 2.2 | 1.7 to 2.1 |
| Dec 31 | 23.4 to 24.6 | 23.3 to 25.4 | 5.2 to 6.2 | 5.0 to 5.9 | 0.1 to 1.2 | 0.2 to 0.4 | 11.3 to 11.6 | 9.6 to 11.8 | 1.2 to 2.3 | 1.1 to 2.1 |
| Jan 15 | 23.8 to 24.6 | 23.9 to 24.5 | 5.2 to 5.4 | 5.2 to 5.4 | 0.4 to 0.4 | 0.2 to 0.3 | 10.4 to 10.5 | 10.0 to 10.6 | 1.4 to 1.6 | 1.3 to 1.6 |

(Bold: red on the screen.)

- **Level, term structure, slope: realistic.** As in round 7. Jan 15's risk reversal is now
  exactly the market's, 5.2 to 5.4.
- **The two-day smile: off, as the bell would have it.** Nov 23 risk reversal 4.6 to 4.8 against
  5.5 to 6.6, butterfly 0.5 to 0.5 against 0.7 to 1.3. Too flat and too little curve, and a
  touch worse than round 7 (4.8 to 5.1, 0.6 to 0.7).
- **Curvature at 25 delta: a shade low** in Nov 30 and Jan 15 (0.2 to 0.3 against 0.4 to 0.4).
  At 10 delta Jan 15 is now inside (1.3 to 1.6 against 1.4 to 1.6); Dec 18 is still just under
  (1.7 to 2.1 against 2.1 to 2.2).
- **The far wings: still too cheap; a little better than round 7, no better than round 6.** Fit
  tab: "far puts (26) -0.20, near puts (41) -0.01, near calls (37) +0.08, far calls (11) -0.49"
  of a market spread. Round 7: -0.25 and -0.55. Round 6: -0.21 and -0.44. Two contracts:
  - Jan 15 430 call (`shots/162.png`): market 0.070 / 0.250, 20.6% to 24.4%; model 0.021 / 0.061,
    18.1% to 20.3%. In round 5 the model was 18.2% to 19.7%. The model's ask has reached the
    market's bid in volatility and no further.
  - Nov 23 370 call, two days, 6% out (`shots/163.png`): market 0.030 / 0.090, 23.5% to 27.4%;
    model 0.012 / 0.028, 21.2% to 23.3%. The whole model quote is under the market's bid. This is
    the price of a 6% jump in two days, and a bell-shaped day does not have it.
- So after four rounds the far calls have not moved. The near strikes are on the market's middle
  (-0.01, +0.08); the calls beyond about 1.5 standard deviations are half a spread cheap. That
  is consistent with everything on the Stock tab: no reaction to rallies, no big day out of calm.

## 3. The hedge (Hedge, `shots/164.png`): realistic

Dec 11, 16 business days:

| sold | stock held now | Black | 1% lower | 1% higher | risk left |
|---|---|---|---|---|---|
| 345 call | +0.50 | +0.60 | +0.46 (Black +0.54) | +0.56 (Black +0.66) | 24% |
| 335 put | -0.34 | -0.25 | -0.42 (Black -0.30) | -0.26 (Black -0.21) | 27% |
| 390 call | +0.01 | +0.02 | +0.01 (Black +0.01) | +0.01 (Black +0.03) | 51% |

- Same as round 7 to the hundredth for the call and the put: ten and nine deltas from Black, in
  the direction a skew asks for; more gamma than Black on the put's downside.
- The far call now starts with +0.01 where it had +0.00; Black has +0.02. Near enough.
- To expiry the paths end at 1 or 0 and at -1 or 0, with the biggest swings near the strike in
  the last days.
- With the hedge tab's "more" closed, the three panels' top lines are readable this time.
- The greeks text is as in round 7 ("No vega or theta: the model has neither, and nothing here
  stands for them"); my view of it is unchanged: it makes sense.

## 4. The spreads (Fit, `shots/161.png`): arranged across expiries

From the Fit tab only. Out of the money, market then model: 0.132 / 0.076, 0.258 / 0.170, 0.449 /
0.457, 0.618 / 0.679, 0.319 / 0.322, 0.195 / 0.205, 0.698 / 0.711, 0.254 / 0.247; all 0.374 /
0.369. In the money 2.488 / 0.330. Nothing has changed: the size out of the money is set from the
market, as the tab says; the two shortest expiries come out at 58% and 66% of the market's width;
in the money the model keeps its out-of-the-money width and I still take that for the realistic
side. I did not look at the shape across strikes this round.

## 5. The fit (Fit, `shots/161.png`): does not close in

- 67% inside, out by 0.29; by expiry 77%, 75%, 75%, 67%, 73%, 69%, 48%, 54%. Break-evens 95%.
  Rounds 3 to 7 read 65% to 68%.
- The bright line on the right-hand plot is flat from about iteration 150 to 920. The loss has
  a faint downward lean over the last third (ending near 0.2), which is presumably why the status
  still read "Still improving" at iteration 900; nothing a trader would see in the prices.
- The forward equals the market's at every expiry, "(+0.00)", and the text now says why: "the
  model's stock is held to the quotes' forward, so the two agree to a cent (no interest rate or
  dividend is modelled: the forward is the quotes' own)". That holds. It is the right way round.
- Dec 31 at 48% and Jan 15 at 54% inside, out by 0.24 and 0.40, remain the worst.

## Does the screen explain what it did not before?

- **Why a day is a bell:** explained; holds for the longer expiries, not for the two shortest,
  and is candid about the cost. Above.
- **Why the forward matches:** explained; holds.
- **Not explained:** why the model has no reaction to a rally when the history two lines below
  shows one of +48%; why the lowest paths fall so fast; why "Still improving" at iteration 900.
- The grey line for the stock that the text promises on the left-hand plot ("to set beside the
  model's line above it") I still could not find. If it is there it cannot be told from the
  model's lines.

## Better and worse since round 7

Better:

- One day's distribution is a single smooth hump; the needles are gone.
- The days' tails: 2.2 to 4.0 after the first days, at the stock's one-year figure, and no
  longer thinning to nothing.
- Clustering in range in every period.
- Far wings a little less cheap: -0.20 and -0.49 from -0.25 and -0.55.
- The forward's match is explained.
- The Hedge panels' top lines are readable.

Worse:

- The day is now a plain bell: less like AAPL's day than round 6's sharp peak was.
- The two-day smile slightly flatter again (risk reversal 4.6 to 4.8, butterfly 0.5).
- The lowest paths fall 30% and more inside two weeks.
- A burst is half gone in 12.3 days, from 15.2.
- Terminal skew and kurtosis now hump in mid December.

Unchanged: no reaction to rallies; far calls half a spread cheap; 67% inside and the two longest
expiries about half; spreads across expiries arranged.

## The ten things that look least realistic, worst first

1. No reaction to a rally: the model's volatility is -2% after a rise of two usual days; AAPL's next day is +48% after such a rise and +43% five days on (`shots/159.png`).
2. Far calls are half a spread cheap and have not moved in four rounds: "far calls (11) -0.49"; Jan 15 430 call at 18.1% to 20.3% against 20.6% to 24.4%; Nov 23 370 call quoted 0.012 / 0.028 under a 0.030 bid (`shots/161.png`, `shots/162.png`, `shots/163.png`).
3. A day is a plain bell curve, so a quiet path cannot have a big day; AAPL's day has a sharp peak and gaps out of calm. The screen says so itself.
4. The worst one path in a hundred falls 30% or more within the first eight to ten business days and stays there (`shots/159.png`).
5. The two-day smile is too flat and too straight: risk reversal 4.6 to 4.8 against 5.5 to 6.6, butterfly 0.5 to 0.5 against 0.7 to 1.3 (`shots/160.png`).
6. After a fall AAPL's volatility is still +53% twenty days later; the model's +41% is half gone in 12.3 days.
7. The fit does not close in: 67% inside, 48% and 54% in the two longest expiries, out by 0.40 of a spread in the longest.
8. Terminal skew and kurtosis hump at three to four weeks (-1.61 and 6.7 for Dec 11) and fall away by January (-1.10 and 2.5), where the market's risk reversal is flat across those expiries.
9. Spreads across expiries are arranged to the market, so untested; the two shortest come out at 58% and 66% of the market's width.
10. The first week's days have thinner tails (excess kurtosis 1.4, 2.6, 2.2) than the stock's calmer year (3.4), where option-fitted tails should be the fatter.
