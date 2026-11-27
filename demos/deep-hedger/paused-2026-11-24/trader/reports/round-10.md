# Round 10: is what the model shows realistic for AAPL? Sixth look, with the stock's history like for like

One sitting, about 20 minutes at the screen, at http://127.0.0.1:9060/deep-hedger/, in my own
window (word `mfdt`). AAPL at $349.17, the close of Thu Nov 19, 208 contracts, 8 expiries from 2 to
41 business days. One fit, watched from its start and paused at iteration 960: "inside the
market's bid and ask: 69% of the model's bids and asks (the others out by 0.33 of a spread), 93%
of its break-evens." Every figure is from that fit.

Not done: Table, Picks and Internals were not opened, so the spreads are judged from the Fit tab
and three hover boxes only, and expectations 13 to 16 rest on round 9's contract-by-contract look.
Single strikes were hovered in one expiry (Jan 15). No earnings date falls inside these expiries.

Verdicts:

| item | verdict | since round 9 |
|---|---|---|
| The stock's moves | off in one thing that matters: a day's skew is five to fifteen times the stock's own; tails a little thin against fifteen years; how volatility moves is the stock's and now shown to be | the history is now like for like, and it settles my round 9 doubt about rallies |
| Smile and term structure | realistic near the money; longer expiries near straight, both far wings cheap | unchanged |
| The hedge | realistic | unchanged |
| The spreads | as round 9 | not looked at again in detail |
| The fit | starts rough, settles in the same place, does not close in | unchanged |

## 1. The stock's moves, like for like (Stock tab, `shots/180.png`)

The table now ends with four grey rows for the stock. The last is the new one: "its days, the
clustering taken out (each day over the volatility the rule gave it), which is what the left
plot's grey curve shows and what a period's distribution there is to be set beside."

| | days | vol, a day | a year | skewness | excess kurtosis | clustering | vol to expiry | skewness | excess kurtosis |
|---|---|---|---|---|---|---|---|---|---|
| Nov 23 | 2 | 1.98% | 31.5% | -0.99 | 2.0 | 0.05 | 31.3% | -0.86 | 1.5 |
| Nov 25 | 4 | 1.70% | 27.0% | -1.62 | 4.2 | 0.16 | 29.7% | -1.01 | 2.4 |
| Nov 30 | 7 | 1.41% | 22.4% | -1.29 | 5.7 | 0.14 | 26.8% | -1.09 | 3.3 |
| Dec 02 | 9 | 1.70% | 26.9% | -0.65 | 1.6 | 0.13 | 27.4% | -0.99 | 2.1 |
| Dec 11 | 16 | 1.64% | 26.1% | -1.69 | 5.9 | 0.14 | 27.9% | -1.10 | 2.6 |
| Dec 18 | 21 | 1.55% | 24.7% | -0.83 | 2.9 | 0.19 | 27.7% | -0.87 | 0.9 |
| Dec 31 | 30 | 1.47% | 23.3% | -0.99 | 4.0 | 0.18 | 26.0% | -0.86 | 1.0 |
| Jan 15 | 41 | 1.52% | 24.2% | -0.62 | 2.5 | 0.19 | 25.0% | -0.82 | 0.8 |
| AAPL itself, since Nov 24 2025 | 250 | 1.57% | 25.0% | -0.47 | 3.4 | 0.09 | | | |
| AAPL itself, since Nov 22 2024 | 500 | 1.82% | 28.9% | +0.30 | 10.0 | 0.28 | | | |
| AAPL itself, since Nov 29 2011 | 3767 | 1.78% | 28.2% | -0.18 | 6.5 | 0.20 | | | |
| its days, clustering out | 3767 | 1.88% | 29.8% | -0.11 | 3.4 | 0.03 | | | |

How I read the like for like: the model's rows are days as they come, clustering included, so
they go beside the fifteen-year row (skew -0.18, excess kurtosis 6.5, clustering 0.20). The left
plot's lines are a day with the clustering out, so they go beside the last row and the broad
grey curve (skew -0.11, excess kurtosis 3.4).

- **Size of a day: realistic.** 1.41% to 1.98% against 1.78% over fifteen years and 1.57% over
  the last one.
- **Skew of a day: off, and now I can say by how much.** The model's days: -0.99, -1.62, -1.29,
  -0.65, -1.69, -0.83, -0.99, -0.62. The stock over fifteen years: -0.18. With the clustering
  out: -0.11. The one- and two-year rows (-0.47, +0.30) show how one big day moves the figure;
  fifteen years do not leave that excuse. The model's day is skewed five to fifteen times as
  much as AAPL's ever has been over a long stretch. On the left plot it is plain to the eye: the
  grey curve is even on both sides, the model's lines all lean, peak to the right of it and tail
  to the left. The screen's allowance stands ("a steeper skew and fatter tails than history's
  are usual" for a distribution fitted to option prices), and some of this is the price of risk,
  not a forecast. But the stock's history says where AAPL's skew comes from: almost none of it
  from the shape of a day (-0.11) and little from the days as they come (-0.18). The market's
  five to six points of risk reversal are there all the same, so in the real stock they must
  come from somewhere the model does not have, and the model makes up the difference inside the
  day.
- **Tails of a day: a little thin against fifteen years.** The model's days, clustering in:
  2.0, 4.2, 5.7, 1.6, 5.9, 2.9, 4.0, 2.5, against the stock's 6.5. Only two periods come near.
  In round 9 I called these realistic against the one-year row (3.4); against the long row they
  are short, by a third to a half on average. Expectation 3 is met in kind (tails from changing
  volatility) and not yet in amount.
- **The answer to falls and rallies: now shown to be the stock's, and my round 9 doubt is
  answered.** The text: "the likeliest numbers for its 3767 days since 2011, used as they are.
  So for the stock and for the model alike: after a fall of two usual days' size the next day's
  volatility is +22%; after such a rise, +0%; a burst of volatility is half gone in 16.8 days."
  The check I could not make last time is the last row's clustering figure: the stock's days
  have 0.20; with the rule's volatility divided out, 0.03. So the rule accounts for nearly all
  of how AAPL's big days follow big days, rallies included. If big up days left something the
  rule missed, it would still be in that 0.03. I withdraw round 9's item 4. The model's own
  clustering, 0.13 to 0.19 after the first two days, sits just under the stock's 0.20.
- **How volatility moves over two months: realistic.** "The typical path's volatility on the
  last day: 0.88 of the start's", where round 9 had 0.75. On the right-hand plot the median dips
  to about 0.9 around the third week and is back near the start by day 41. A drift of a tenth
  over two months I would not argue with. The paths range from about half to twice the start,
  with bursts that fade over weeks; no freak path.
- **The fan of paths: realistic.** The 10 lowest end at 0.60 to 0.78 of the forward at 41 days,
  the 10 highest at 1.20 to 1.32, both reached gradually.
- **The move to expiry: off at the longer end, too close to normal.** Skewness -0.82 to -1.10
  throughout. Excess kurtosis 1.5, 2.4, 3.3, 2.1, 2.6, then 0.9, 1.0, 0.8 for the three longest.
  A month and a half of AAPL with tails barely fatter than a normal distribution's. This is the
  same fact as the straight long-dated smiles below. The stock's own figure for moves of 21 to
  41 days is not on the screen, so this is my judgement and the smile's, not history's.
- **Mean of a day**, -0.62 to -2.57 bp: what a log return shows with the forward held. Fine.

## 2. The smile and the term structure (Smile `shots/181.png`; Chain `shots/183.png`, `shots/184.png`; Fit `shots/182.png`)

| expiry | at the money | model's | 25-delta risk reversal | model's | 25-delta butterfly | model's | 10-delta risk reversal | model's | 10-delta butterfly | model's |
|---|---|---|---|---|---|---|---|---|---|---|
| Nov 23 | 24.9 to 26.1 | 24.8 to 25.7 | 5.5 to 6.6 | **4.6 to 5.0** | 0.7 to 1.3 | 0.6 to 0.7 | 8.5 to 9.2 | 8.6 to 9.2 | 1.6 to 1.6 | 1.9 to 2.2 |
| Nov 25 | 26.4 to 29.5 | 26.4 to 27.9 | 5.5 to 6.4 | 5.2 to 5.8 | -1.0 to 0.0 | **0.4 to 0.5** | 10.8 to 11.6 | 9.5 to 10.9 | 0.4 to 1.8 | 1.4 to 2.1 |
| Nov 30 | 22.6 to 25.2 | 22.6 to 25.5 | 4.1 to 5.8 | 4.1 to 5.1 | 0.7 to 0.9 | 0.3 to 0.5 | 8.3 to 12.6 | 7.8 to 10.1 | 0.6 to 2.8 | 1.0 to 2.2 |
| Dec 02 | 24.2 to 26.6 | 23.2 to 27.1 | 3.5 to 6.2 | 4.0 to 5.5 | -0.8 to 0.6 | 0.2 to 0.6 | 9.1 to 12.8 | 7.5 to 11.0 | -0.9 to 3.5 | 0.7 to 2.5 |
| Dec 11 | 24.5 to 26.0 | 24.8 to 26.2 | 5.2 to 6.3 | 5.2 to 5.8 | 0.5 to 0.6 | 0.3 to 0.5 | 11.5 to 13.2 | 10.1 to 11.5 | 1.8 to 2.8 | 1.5 to 2.1 |
| Dec 18 | 24.6 to 25.5 | 24.9 to 25.7 | 5.4 to 5.8 | 5.3 to 5.6 | 0.3 to 0.4 | 0.3 to 0.4 | 11.0 to 12.1 | 10.5 to 11.2 | 2.1 to 2.2 | **1.5 to 1.8** |
| Dec 31 | 23.4 to 24.6 | 23.4 to 25.5 | 5.2 to 6.2 | 4.9 to 5.7 | 0.1 to 1.2 | 0.1 to 0.3 | 11.3 to 11.6 | 9.4 to 11.5 | 1.2 to 2.3 | 0.9 to 1.9 |
| Jan 15 | 23.8 to 24.6 | 24.1 to 24.8 | 5.2 to 5.4 | 5.1 to 5.3 | 0.4 to 0.4 | 0.2 to 0.3 | 10.4 to 10.5 | 9.8 to 10.4 | 1.4 to 1.6 | 1.2 to 1.4 |

(Bold: red on the screen.) This is round 9's table to within a tenth or two.

- **Level, term structure, 25-delta slope: realistic.** Only the two-day risk reversal is out
  (4.6 to 5.0 against 5.5 to 6.6).
- **The long-dated smiles: off, near straight lines.** From Dec 11 on, the 10-delta risk
  reversal is at or under the market's low edge (Dec 11 10.1 to 11.5 against 11.5 to 13.2; Jan
  15 9.8 to 10.4 against 10.4 to 10.5) and the butterflies are low at both deltas (Dec 18
  10-delta 1.5 to 1.8 against 2.1 to 2.2, red; Jan 15 25-delta 0.2 to 0.3 against 0.4 to 0.4).
  On the Chain the Jan 15 lines run straight down from the 285 put and only flatten at the last
  calls (`shots/183.png`). Expectation 8's worry, unchanged since round 9.
- **The far wings: too cheap, unchanged.** Fit tab: "far puts (27) -0.35, near puts (40) +0.03,
  near calls (37) +0.14, far calls (11) -0.53" of a market spread (round 9: -0.33, -0.01, +0.10,
  -0.52). Two contracts, bid against bid and ask against ask:
  - Jan 15 430 call: market 0.070 / 0.250, 20.6% to 24.4%; model 0.016 / 0.045, 17.7% to 19.7%.
    The model's ask is under the market's bid, as in every round since the fifth.
  - Jan 15 285 put: market 0.990 / 1.060, 33.5% to 33.9%; model 0.895 / 1.068, 32.8% to 34.0%.
    The ask is on the market's; the bid is a dime low. Here the miss is the model's spread (0.17
    against 0.07), not its level.
- **Near the money the model has drifted a little dear on calls:** near calls +0.14 of a spread,
  from +0.02 in round 6 and +0.10 in round 9. Still inside, but it has moved the same way four
  rounds running, as the far calls stay cheap: the call side is being bent to a straighter line.

## 3. The hedge (Hedge, `shots/185.png`): realistic

Dec 11, 16 business days:

| sold | stock held now | Black | 1% lower | 1% higher | risk left |
|---|---|---|---|---|---|
| 345 call | +0.51 | +0.60 | +0.44 (Black +0.54) | +0.57 (Black +0.66) | 23% |
| 335 put | -0.31 | -0.25 | -0.37 (Black -0.30) | -0.28 (Black -0.21) | 26% |
| 390 call | -0.00 | +0.02 | -0.00 (Black +0.01) | +0.00 (Black +0.03) | 52% |

- Call nine deltas under Black, put six more short (nine in round 9): the direction a skew asks
  for, the put now nearer to Black.
- Six to seven deltas per 1% on the call, as Black; paths end at one share or none.
- The far call is back to no stock at the start (-0.00) and none 1% higher; the smallest of
  matters, and the Hedge text says the model leaves such options unhedged.
- The screen on greeks reads as in rounds 7 to 9: "No vega or theta: the model has neither, and
  nothing here stands for them". Honest; nothing yet in their place.

## 4. The spreads (Fit, `shots/182.png`)

Out of the money, market then model: 0.132 / 0.077, 0.258 / 0.170, 0.449 / 0.452, 0.618 / 0.682,
0.319 / 0.318, 0.195 / 0.201, 0.698 / 0.700, 0.254 / 0.252; all 0.374 / 0.366. In the money 2.488 /
0.327. To the cent what round 9 showed: sized to the market per expiry ("arranged, not found"),
the two shortest at 58% and 66% of the market's width. The hover boxes still give one charge "a
side" (0.015 on the Jan 430 call, 0.083 on the Jan 285 put). I have nothing new on the shape
across strikes; round 9's Dec 11 table stands.

## 5. The fit (Fit, `shots/182.png`; start `shots/177.png`)

- **Starts rough:** iteration 40, "55% ... (the others out by 0.86 of a spread), 63% of its
  break-evens. Just started: these are not fitted prices yet."
- **Settles, and in the same place as before:** 69%, 0.33, 93% at iteration 960. By expiry 77%,
  77%, 71%, 71%, 77%, 65%, 54%, 56% inside and out by 0.26, 0.22, 0.24, 0.23, 0.38, 0.43, 0.28,
  0.47. Round 9: 68%, 0.32, 94%, the same pattern expiry by expiry.
- **Does not close in.** The loss is flat from about iteration 150. The two ends remain the
  weak places: break-evens 77% for the two-day expiry (85% last round), 85% and 87% for Jan 15
  and Dec 18.

## Where this meets and misses EXPECTATIONS.md

| | expectation | this round |
|---|---|---|
| 1 | days like a real stock's | met in kind (one hump, no flat days with jumps); the lean is not the stock's |
| 2 | no freak, dead or flat paths | met |
| 3 | fat tails from changing volatility | met in kind; days' kurtosis 1.6 to 5.9 against the stock's 6.5; the move to 21 to 41 days nearly normal (0.8 to 1.0) |
| 4 | clustering from history, judged against it | met, and now checkable: the rule takes the stock's clustering from 0.20 to 0.03; model 0.13 to 0.19 |
| 5 | no trend; puts and calls line up | met (forward "(+0.00)" at every expiry; pairs not rechecked this round) |
| 6 | more movement on an event date | not testable here |
| 7 | the measures worth reading | all there, with the stock's beside them |
| 8 | level, slope, curvature, wings; no straight lines at long expiries | level and 25-delta slope met; long-dated curvature and far wings missed |
| 9 | bid against bid, ask against ask | met near the money (round 9); far strikes miss on one or both sides |
| 10 | how far the misses are, near the money first | shown: 0.33 of a spread; near strikes +0.03 and +0.14 |
| 11 | tick-wide far quotes must not bend the wing | the far quotes missed are 7 to 18 cents wide, not a tick |
| 12 | starts rough, settles, same place again | met |
| 13 to 16 | spreads | as round 9: size about the market's out of the money; no knowledge of the contract's liquidity; the same charge a side |
| 17 to 19 | one trade a day, close to Black, no churning | met; six to nine deltas from Black |
| 20 | puts as protection | not shown |
| greeks | what stands in their place | said honestly that nothing does yet |

## What I would want on the screen to judge realism better

- The stock's own moves over 2, 16 and 41 days (volatility, skewness, excess kurtosis) beside
  the model's "vol to expiry" columns. The like for like stops at one day, and the open question
  is now at one to two months.
- What the market's smile implies for those same three figures.
- Where AAPL's long-horizon skew comes from in history, if not from the day: the same three
  figures for the stock's falls and rises separately would show it.
- The wings beyond 10 delta, by expiry, on the Smile tab.
- The grey curve's peak and the model's on the same footing: the model's day "at the starting
  volatility" peaks at 28 to 41, the stock's curve near 27, and I cannot tell how much of that
  is level and how much is shape.

## Better and worse since round 9

Better:

- The stock's history is like for like: fifteen years, and its days with the clustering out,
  as a row and as a curve on the plot.
- The volatility rule is shown to fit the stock (clustering 0.20 down to 0.03), rallies
  included; my round 9 objection is answered.
- The typical path's volatility ends at 0.88 of its start, from 0.75.
- The put's hedge is nearer to Black (six deltas, from nine).

Worse:

- Against fifteen years the day's skew is further out than I could say last round: -0.6 to
  -1.7 against -0.18.
- Against fifteen years the days' tails are thin (mostly 2 to 4 against 6.5), where against one
  year they looked right.
- The move to the three longest expiries has lost what tails it had: 0.9, 1.0, 0.8 from 1.8,
  1.8, 1.7.
- Near calls a little dearer again (+0.14), far wings no better (-0.35, -0.53).

Unchanged: the smile table; 69% inside and the two longest expiries half inside; one spread size
per expiry; nothing in place of the greeks.

## The ten things that look least realistic, worst first

1. A day's skew of -0.62 to -1.69 in every period, where AAPL's is -0.18 over fifteen years and -0.11 with the clustering out: the model gets the market's skew from the shape of a day, which the stock's history says is not where it lives (`shots/180.png`).
2. The long-dated smiles are near straight lines: from Dec 11 on the 10-delta risk reversal and both butterflies are at or under the market's low edge, and the whole move to 21 to 41 days has excess kurtosis 0.9, 1.0, 0.8 (`shots/181.png`, `shots/183.png`).
3. Both far wings too cheap and not moving: "far puts (27) -0.35 ... far calls (11) -0.53" of a spread; Jan 15 430 call 0.016 / 0.045 against 0.070 / 0.250 (`shots/182.png`, `shots/183.png`).
4. The days' tails are thin against the stock's long record: excess kurtosis 2.0, 4.2, 5.7, 1.6, 5.9, 2.9, 4.0, 2.5 against 6.5.
5. The fit does not close in: 69% inside, 54% and 56% for the two longest expiries, the longest out by 0.47 of a spread for the second round running.
6. The call side is being straightened: near calls +0.14 of a spread dear and rising round by round while far calls stay half a spread cheap.
7. Spreads are sized per expiry from the market and carry the same charge a side; the Jan 15 285 put is 0.17 wide in the model against 0.07 in the market, and the two shortest expiries are 58% and 66% of the market's width.
8. The two-day expiry: 25-delta risk reversal 4.6 to 5.0 against 5.5 to 6.6, and only 77% of its break-evens inside.
9. The hedge sits nine deltas under Black on a three-week call (+0.51 against +0.60) and starts a far call with no stock (-0.00 against +0.02) (`shots/185.png`).
10. Nothing stands in place of vega or theta yet; the screen says so, and names what would.
