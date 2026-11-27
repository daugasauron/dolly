# Round 9: is what the model shows realistic for AAPL? Fifth look, now also against EXPECTATIONS.md

One sitting, about 25 minutes at the screen, at http://127.0.0.1:9060/deep-hedger/, in my own
window (word `hsbp`); nobody else's clicks this time. AAPL at $349.17, the close of Thu Nov 19
("3 days old"), 208 contracts, 8 expiries from 2 to 41 business days. One fit, watched from its
start and paused at iteration 980: "inside the market's bid and ask: 68% of the model's bids and
asks (the others out by 0.32 of a spread), 94% of its break-evens." Every figure is from that fit.
The status still read "Still improving" at iteration 940; the inside share had been flat since
about iteration 250.

Not done: Picks and Internals were not opened. The Table was read for one expiry (Dec 11). Single
strikes were hovered in two expiries (Nov 23, Jan 15). There is no earnings date inside these
expiries, so expectation 6 could not be tested.

Verdicts:

| item | verdict | since round 8 |
|---|---|---|
| The stock's moves | off in two places: a day's skew is now two to four times the stock's, and the rule for how volatility moves no longer has the stock's own count beside it; the rest realistic | the volatility rule now comes from AAPL's history, not from the quotes |
| Smile and term structure | realistic near the money; the longer expiries are close to straight lines and both far wings are cheap | far puts worse, longer wings flatter |
| The hedge | realistic | unchanged |
| The spreads | realistic near the money, contract by contract; one size per expiry, arranged; symmetric | first contract-by-contract look since round 5 |
| The fit | starts rough, settles, and settles where it did before; does not close in further | unchanged |

## 1. The stock's moves (Stock tab, `shots/168.png`)

| period ends | day | vol, a day | a year | skewness | excess kurtosis | clustering | vol to expiry | skewness | excess kurtosis |
|---|---|---|---|---|---|---|---|---|---|
| Nov 23 | 2 | 1.98% | 31.5% | -1.01 | 2.5 | 0.08 | 31.3% | -0.91 | 2.3 |
| Nov 25 | 4 | 1.67% | 26.6% | -1.71 | 5.5 | 0.09 | 29.8% | -1.17 | 3.8 |
| Nov 30 | 7 | 1.36% | 21.5% | -1.14 | 4.9 | 0.07 | 27.3% | -1.36 | 6.6 |
| Dec 02 | 9 | 1.69% | 26.8% | -0.87 | 3.1 | 0.17 | 27.3% | -1.19 | 3.9 |
| Dec 11 | 16 | 1.63% | 25.9% | -1.92 | 6.3 | 0.12 | 26.0% | -1.03 | 2.2 |
| Dec 18 | 21 | 1.55% | 24.7% | -1.15 | 3.7 | 0.17 | 24.5% | -0.96 | 1.8 |
| Dec 31 | 30 | 1.41% | 22.4% | -1.11 | 3.8 | 0.19 | 23.8% | -0.98 | 1.8 |
| Jan 15 | 41 | 1.54% | 24.5% | -0.76 | 2.1 | 0.16 | 23.8% | -0.95 | 1.7 |
| AAPL itself, since Nov 24 2025 | 250 days | 1.57% | 25.0% | -0.47 | 3.4 | 0.09 | | | |
| AAPL itself, since Nov 22 2024 | 500 days | 1.82% | 28.9% | +0.30 | 10.0 | 0.28 | | | |

### How volatility moves: after falls, after rallies, how long a burst lasts

The screen now says where these come from: "its logarithm keeps 0.96 of itself a day, a move of
two usual sizes down raises the next day's volatility by +22%, two up by +0%. Those three numbers
are not fitted to the option quotes: today's quotes do not say how volatility clusters. They are
the likeliest ones for the stock's own daily closes of the last fifteen years under the same rule,
and the fit holds them." And in short: "From AAPL's own days since 2011, not from the quotes:
after a fall of two usual days' size, the next day's volatility is +22%; after such a rise, +0%; a
burst of volatility is half gone in 16.8 days."

- **This is what expectation 4 asks for,** nearly word for word ("these kind of parameters
  should come separately from historical stock only time series"). The rule is the stock's, the
  fit cannot bend it to buy a smile, and the three numbers were the same at the start of the fit
  and at the end.
- **After a fall: realistic.** +22% the next day. This is close to what I said from experience
  in rounds 5 and 6 (a tenth to a quarter) and well under the +36% to +67% the fit chose when it
  was free to.
- **How long a burst lasts: realistic, on the short side.** Half gone in 16.8 days. The longest
  yet (6.5, 15.2, 12.3 before). I would still say weeks to months for AAPL, and the count shown
  in rounds 7 and 8 had the stock still as lively twenty days after a fall as on the day after.
- **After a rally: I cannot confirm it from the screen, and it disagrees with what the screen
  showed before.** The rule says +0%. In rounds 7 and 8 the same tab carried a plain count:
  "AAPL itself since 2011 ... after such a rise (151 days) +48%, +43% and +12%", and after a fall
  "+54% ... +37% ... +53%". That sentence is gone. So the screen now gives me the rule's answer
  for the stock (+22%, +0%) and no longer the stock's own count (+54%, +48%) to hold it against.
  The two are not the same measure, and I can think of a way they could both be true: big days
  come when volatility is already up, and the 0.96 carries that on by itself. But I cannot check
  that from what is shown. By the expectation's own words ("if the simulated volatility behaves
  unlike the stock's history after a rally or after a fall, say so"): after a rally the model
  does nothing, and the last history I was shown says the stock does something.
- **Clustering figure: realistic, low side.** 0.07 to 0.19 against the stock's 0.09 and 0.28.
  Lower than round 8's 0.19 to 0.29, as a +22% rule would give.
- **The volatility paths: realistic.** Bursts to about twice the start that fade over weeks; no
  saw, no freak path (expectation 2). "The typical path's volatility on the last day: 0.75 of the
  start's": the median slides by a quarter in two months. That says today's volatility is taken
  to be above its usual level; at 25% a year for AAPL I would not have said so.

### The days themselves

- **Size: realistic.** 1.36% to 1.98% a day against 1.57% and 1.82%.
- **Skew of a day: off, too negative.** -1.01, -1.71, -1.14, -0.87, -1.92, -1.15, -1.11, -0.76,
  against the stock's -0.47 and +0.30. In round 8 these were -0.71 down to +0.17. What happened
  is plain: the fit used to get the smile's slope from the +41% reaction to falls; held to +22%,
  it now puts the slope into the shape of each day. On the left-hand plot every period's hump
  now leans, with a long tail to the left. The screen allows for some of this ("a steeper skew
  and fatter tails than history's are usual") and I agree with the direction. Two to four times
  the stock's own figure, in every period, is more than "steeper".
- **Tails of a day: realistic.** Excess kurtosis 2.5, 5.5, 4.9, 3.1, 6.3, 3.7, 3.8, 2.1 against
  3.4 and 10.0. At or above the stock's calmer year in six periods of eight; this is the first
  round where the days' tails are fatter than history's, as option-fitted tails should be.
- **Shape of a day (left-hand plot): believable.** One hump per period, peaks of 25 to 39,
  sharper than round 8's bell (32) and leaning left. No needles, no flat days with jumps
  (expectation 1).
- **The fan of paths: realistic.** The 10 lowest reach 0.60 to 0.78 of the forward at 41 days
  and get there gradually; round 8's falls of 30% inside two weeks are gone. The 10 highest end
  at 1.20 to 1.37.
- **The move to expiry.** Skewness -0.91 to -1.36, flat to slightly easing with time; excess
  kurtosis 2.3 to 6.6 in the first nine days, then 2.2, 1.8, 1.8, 1.7. The round 8 hump in mid
  December is gone. The tails of the whole move now thin out with the horizon faster than I
  would expect when volatility clusters: at 21 to 41 days an excess kurtosis under 2 is a nearly
  normal month, and that is where the longer wings go missing (below).
- **No trend (expectation 5): met.** Model's forward equals the quotes' at every expiry, "(+0.00)".

## 2. The smile and the term structure (Smile `shots/169.png`; Chain `shots/167.png`, `shots/172.png` to `shots/174.png`)

| expiry | at the money | model's | 25-delta risk reversal | model's | 25-delta butterfly | model's | 10-delta risk reversal | model's | 10-delta butterfly | model's |
|---|---|---|---|---|---|---|---|---|---|---|
| Nov 23 | 24.9 to 26.1 | 24.4 to 25.4 | 5.5 to 6.6 | **4.7 to 5.0** | 0.7 to 1.3 | 0.8 to 0.9 | 8.5 to 9.2 | 8.8 to 9.4 | 1.6 to 1.6 | **2.3 to 2.6** |
| Nov 25 | 26.4 to 29.5 | 26.4 to 27.8 | 5.5 to 6.4 | 5.3 to 5.9 | -1.0 to 0.0 | **0.5 to 0.6** | 10.8 to 11.6 | 9.8 to 11.1 | 0.4 to 1.8 | 1.6 to 2.4 |
| Nov 30 | 22.6 to 25.2 | 22.5 to 25.3 | 4.1 to 5.8 | 4.1 to 5.1 | 0.7 to 0.9 | 0.3 to 0.5 | 8.3 to 12.6 | 7.7 to 9.9 | 0.6 to 2.8 | 1.0 to 2.2 |
| Dec 02 | 24.2 to 26.6 | 23.1 to 27.0 | 3.5 to 6.2 | 3.8 to 5.3 | -0.8 to 0.6 | 0.2 to 0.6 | 9.1 to 12.8 | 7.3 to 10.5 | -0.9 to 3.5 | 0.8 to 2.6 |
| Dec 11 | 24.5 to 26.0 | 24.8 to 26.2 | 5.2 to 6.3 | 5.1 to 5.7 | 0.5 to 0.6 | 0.3 to 0.4 | 11.5 to 13.2 | 10.2 to 11.4 | 1.8 to 2.8 | 1.5 to 2.0 |
| Dec 18 | 24.6 to 25.5 | 24.8 to 25.6 | 5.4 to 5.8 | 5.4 to 5.7 | 0.3 to 0.4 | 0.3 to 0.4 | 11.0 to 12.1 | 10.6 to 11.3 | 2.1 to 2.2 | **1.5 to 1.9** |
| Dec 31 | 23.4 to 24.6 | 23.2 to 25.5 | 5.2 to 6.2 | 4.8 to 5.7 | 0.1 to 1.2 | 0.2 to 0.3 | 11.3 to 11.6 | 9.4 to 11.5 | 1.2 to 2.3 | 0.9 to 1.9 |
| Jan 15 | 23.8 to 24.6 | 24.1 to 24.8 | 5.2 to 5.4 | 5.0 to 5.3 | 0.4 to 0.4 | 0.2 to 0.2 | 10.4 to 10.5 | 9.8 to 10.4 | 1.4 to 1.6 | 1.1 to 1.4 |

(Bold: red on the screen.)

- **Level and term structure: realistic.** Overlapping the market at every expiry.
- **Slope at 25 delta: realistic.** Inside the market everywhere but the two-day expiry (4.7 to
  5.0 against 5.5 to 6.6), as before.
- **Slope at 10 delta: off from December on, a little low.** Dec 11 10.2 to 11.4 against 11.5 to
  13.2; Dec 18 10.6 to 11.3 against 11.0 to 12.1; Jan 15 9.8 to 10.4 against 10.4 to 10.5. In
  round 8 these overlapped. The far put side has sagged.
- **Curvature: off at the longer expiries, low at both deltas.** 25-delta butterfly Dec 11 0.3
  to 0.4 against 0.5 to 0.6, Jan 15 0.2 to 0.2 against 0.4 to 0.4. 10-delta Dec 11 1.5 to 2.0
  against 1.8 to 2.8, Dec 18 1.5 to 1.9 against 2.1 to 2.2 (red), Jan 15 1.1 to 1.4 against 1.4
  to 1.6. Every one on the low side. The two-day expiry goes the other way: 2.3 to 2.6 against
  1.6 (red), too much curve at 10 delta, the leaning day at work.
- **To the eye (Chain):** the two-, four- and seven-day smiles are real smiles, with the put
  side steep and the call side turning up, and on the in-the-money side the model's line now
  bends up through the market's faint bars. From Dec 11 on, the model's two lines are close to
  straight, sloping down from the far puts and only flattening at the last calls (`shots/167.png`,
  `shots/172.png` for Jan 15). This is the picture expectation 8 calls serious: "some smiles are
  just lines, especially longer dated ones". In fairness the market's own Jan 15 bars are also
  near a line across most of the strikes kept, and turn up only at the last call; the model
  follows the line and misses the turn.
- **The far wings: too cheap, far puts worse than before.** Fit tab (`shots/170.png`): "far puts
  (27) -0.33, near puts (40) -0.01, near calls (37) +0.10, far calls (11) -0.52" of a market
  spread. Round 8: -0.20 and -0.49. Jan 15 430 call (`shots/172.png`): market 0.070 / 0.250, 20.6%
  to 24.4%; model 0.020 / 0.048, 18.1% to 19.8%. That quote has not moved in five rounds. By
  expectation 11 a far quote a tick wide "carries no information"; this one is 18 cents wide
  and the model's ask is under its bid.
- **Puts and calls of one strike line up (expectation 5): met.** Nov 23 365: call 22.1% to
  23.3%, put 21.4% to 23.8% (`shots/173.png`, `shots/174.png`); the put's break-evens, 15.623 /
  15.657, are the call's (0.112 / 0.113) plus parity to within a cent. In round 5 the same pair
  was 11 cents apart.
- **A small oddity:** the Jan 15 430 call's "break-even to buy 0.035, to sell 0.033", the wrong
  way round by two tenths of a cent. Path noise, I take it; on a three-cent option it shows.

## 3. The hedge (Hedge, `shots/175.png`): realistic

Dec 11, 16 business days:

| sold | stock held now | Black | 1% lower | 1% higher | risk left |
|---|---|---|---|---|---|
| 345 call | +0.52 | +0.60 | +0.47 (Black +0.54) | +0.58 (Black +0.66) | 23% |
| 335 put | -0.34 | -0.25 | -0.39 (Black -0.30) | -0.29 (Black -0.21) | 26% |
| 390 call | +0.01 | +0.02 | +0.01 (Black +0.01) | +0.01 (Black +0.03) | 55% |

- **Close to Black (expectation 18): met, at a distance of 8 to 9 deltas.** Under Black on the
  call, more short on the put: the direction a skew asks for. "Close" is a matter of taste; I
  would call 8 deltas on a three-week option the far end of close.
- **As the stock moves:** 5 to 6 deltas per 1% on both, as Black. The put's extra gamma of
  rounds 7 and 8 (8 per 1%) has gone with the weaker reaction to falls.
- **To expiry (expectation 18): met.** In-the-money paths end at one share, the others at none.
- **One trade a day (17): met as shown;** the holdings step once per business day.
- **No churning (19): met as far as I can see.** Hedge cost 0.038 on an 11.80 option, 0.026 on a
  3.80 one (`shots/176.png`); the paths wander but do not saw.
- **Puts as protection (20): not on the screen.** The only hedge shown is stock. The model's
  world has the downside tail the expectation speaks of (terminal skew about -1, the lowest paths
  at 0.60 to 0.78); whether a put is worth its spread against it, nothing here shows.

### What stands in place of the greeks

The expectation: "The screen should say in its own words what stands in their place. If it does
not, that is a finding." The Hedge tab says: "No vega and no theta, and nothing on this screen
that does their job. ... Vega's use, setting one option against another, is done in this model by
how two contracts' hedged results move together across the paths; the screen does not show that
yet." And the Table: "No vega or theta columns: the model has neither, and nothing here stands for
them".

- As an explanation it still makes sense to a trader, and it agrees with the commissioner that
  vega belongs to Black-Scholes.
- Against the expectation it is half met: the screen says in its own words what *would* stand in
  vega's place, and that it is not there. Nothing stands in theta's place and nothing is
  promised. So the finding is: said honestly, not yet shown.

## 4. The spreads (Table for Dec 11, `shots/176.png`; Fit, `shots/170.png`)

Dec 11, model bid against market bid and model ask against market ask (expectation 9: no mids):

| contract | market bid | model bid | market ask | model ask | market spread | model spread |
|---|---|---|---|---|---|---|
| 345 call | 11.40 | 11.537 | 12.35 | 12.022 | 0.95 | 0.49 |
| 355 call | 6.00 | 6.033 | 6.55 | 6.489 | 0.55 | 0.46 |
| 360 call | 4.00 | 4.043 | 4.40 | 4.459 | 0.40 | 0.42 |
| 370 call | 1.48 | 1.489 | 1.67 | 1.786 | 0.19 | 0.30 |
| 375 call | 0.70 | 0.816 | 0.97 | 1.049 | 0.27 | 0.23 |
| 385 call | 0.20 | 0.186 | 0.32 | 0.313 | 0.12 | 0.13 |
| 390 call | 0.12 | 0.074 | 0.17 | 0.164 | 0.05 | 0.09 |
| 350 put | 8.30 | 8.399 | 8.80 | 8.882 | 0.50 | 0.48 |
| 340 put | 4.80 | 4.819 | 5.20 | 5.279 | 0.40 | 0.46 |
| 335 put | 3.60 | 3.590 | 4.10 | 4.030 | 0.50 | 0.44 |
| 325 put | 2.04 | 1.972 | 2.41 | 2.339 | 0.37 | 0.37 |
| 315 put | 1.15 | 1.070 | 1.55 | 1.361 | 0.40 | 0.29 |
| 310 put | 0.88 | 0.785 | 1.02 | 1.042 | 0.22 | 0.26 |
| 300 put | 0.53 | 0.409 | 0.79 | 0.612 | 0.26 | 0.20 |

- **Bid against bid, ask against ask, near the money: realistic.** From the 335 put to the 370
  call the model's bid is within 1 to 10 cents of the market's bid and its ask within 6 to 12
  cents of the market's ask, on options worth 1.50 to 8.50. That is a match on both sides, not
  only a middle inside (expectations 9 and 10, "near the money first").
- **Far puts: both sides low.** 300 put: bid 0.409 against 0.53, ask 0.612 against 0.79. 315
  put: ask 1.361 against 1.55. The whole quote is shifted down, 7 to 18 cents. The same "far
  puts -0.33" in contracts.
- **Size, contract by contract (expectation 13): about the market's.** Within a dime at twelve
  of these fourteen strikes; the exceptions are the 345 call (0.49 against 0.95, a wide market
  quote just in the money) and the 315 put.
- **Shape across strikes: realistic.** 0.48 at the money falling to 0.09 to 0.20 at the wings.
- **Liquid tight, illiquid wide (expectation 14): not met.** The model's spread is a smooth
  function of strike with one size per expiry, set from the market's average. It does not know
  that the 370 call is 0.19 wide and the 375 call 0.27, or that a contract is hard to leave. In
  the money it keeps its out-of-the-money width (0.24 for the 300 call) where the market shows
  3.25. Across expiries the model's size follows the market's (0.132 / 0.076, 0.258 / 0.166,
  0.449 / 0.447, 0.618 / 0.681, 0.319 / 0.317, 0.195 / 0.205, 0.698 / 0.715, 0.254 / 0.251)
  because it is set to; the Fit tab says "the match is arranged, not found".
- **"Should not come out far too small" (16): met out of the money; the two shortest expiries
  are at 58% and 64% of the market's width.** Whether spreads widen when volatility is high, one
  day's chain cannot show.
- **Bid and ask need not sit evenly (15): not met.** Every hover box reads "a charge for the
  risk of 0.016 a side": the same on the buy side and the sell side. Being short the 300 put and
  being long it are charged alike.

## 5. The fit (Fit, `shots/170.png`; start `shots/166.png`)

- **Starts rough and settles (expectation 12): met.** At iteration 40: "53% of the model's bids
  and asks (the others out by 0.89 of a spread), 60% of its break-evens. Just started: these are
  not fitted prices yet." At 980: 68%, 0.32, 94%. The early smiles on the Chain were visibly
  wrong (bid lines curling under the market) and came right.
- **Settles at the same place when started again (12): met for the headline.** 65% to 68% inside
  in every session since round 3; by expiry 77%, 75%, 73%, 71%, 75%, 63%, 52%, 56% now, the same
  pattern as before. What moves between fits is the detail: which far contract is a few cents
  out, and (round 4) which picks appear.
- **How far the misses are (10):** out by 0.32 overall; 0.18 to 0.32 through Dec 11, then 0.39,
  0.29, 0.47. The longest expiry is the furthest out and getting no closer (0.40, 0.41, 0.47 over
  the last three rounds).
- **Closing in:** no. The loss falls from 3.14 to about 0.3 by iteration 150 and wanders between
  0.17 and 0.5 after; its last point is its highest in 400 iterations.
- **Break-evens:** 85% for the two-day expiry and 83% for Jan 15, 90% to 100% between. The same
  two ends as always.

## Where this meets and misses EXPECTATIONS.md

| | expectation | this round |
|---|---|---|
| 1 | days like a real stock's, not flat with jumps | met: one hump, fat-tailed, leaning left |
| 2 | no freak, dead or flat paths | met |
| 3 | fat tails from volatility that changes | met for the days (kurtosis 2.1 to 6.3); the whole move at 3 to 6 weeks is thin (1.7 to 2.2) |
| 4 | clustering from the stock's history, judged against it | met in how it is made; after a fall realistic (+22%); after a rally +0%, and the count it could be checked against is no longer shown |
| 5 | no trend; puts and calls of a strike line up | met |
| 6 | more movement on an event date | not testable here |
| 7 | the measures worth reading | all on the Stock tab |
| 8 | right level, slope, curvature, wings; no straight lines at the longer expiries | level and slope met; curvature low from Dec 11 on and the lines near straight there: missed |
| 9 | bid against bid, ask against ask | met near the money; far puts low on both sides |
| 10 | not the inside share alone; how far, near the money first | shown: 0.32 of a spread, near strikes -0.01 and +0.10 |
| 11 | tick-wide far quotes must not bend the wing | the far quotes missed are not tick-wide (0.07 / 0.25) |
| 12 | starts rough, settles, same place again | met |
| 13 | spread about the market's, contract by contract | met out of the money within about a dime |
| 14 | liquid tight, illiquid wide | missed: one size per expiry, no knowledge of the contract |
| 15 | bid and ask need not sit evenly | missed: the same charge a side |
| 16 | not far too small; wider when volatility is high | first part met but for the two shortest expiries; second not testable |
| 17 | one trade a day | met as shown |
| 18 | close to Black's delta; one share or none at expiry | met, 8 to 9 deltas from Black |
| 19 | no churning | met as far as shown |
| 20 | puts as protection worth their spread | not shown |
| greeks | the screen says what stands in their place | says so honestly; nothing shown in their place yet |

One correction to myself in the light of expectation 3. In round 8 I counted it against the model
that "a quiet path cannot have a big day". The commissioner wants exactly that: tails from
changing volatility, "not from jumps put in by hand". I withdraw it as a fault of design. What
remains is its consequence, which is a matter of fact on the screen: the two-day and the far
quotes are where the model is short.

## What I would want on the screen to judge realism better

- The stock's own count after falls and after rallies, back beside the rule's +22% and +0%, and
  the same count made on the model's paths. Then "does the simulated volatility behave like the
  stock's after a rally" is one line to read.
- The stock's moments over the model's horizons (2, 16, 41 days) beside "vol to expiry,
  skewness, excess kurtosis", and what the market's smile implies for the same three.
- The wings beyond 10 delta on the Smile tab, by expiry, and in-the-money strikes there too.
- The stock's day-skew year by year; two windows that give -0.47 and +0.30 do not tell me what
  the model's -1.1 should be held against.
- The model's charge on the buy side and on the sell side separately, if they ever differ.
- How two contracts' hedged results move together, which the screen itself names as what would
  stand for vega.
- A hedge with a put in it, for expectation 20.

## Better and worse since round 8

Better:

- How volatility clusters is now the stock's own, held through the fit, and said so.
- The reaction to a fall is a believable size; a burst lasts longer than in any earlier round.
- The days' tails are at or above the stock's calmer year.
- The lowest paths fall gradually; the mid-December hump in terminal skew is gone.
- Puts and calls of one strike agree to a cent; the in-the-money side of the short smiles bends
  the right way.
- The Table says in its heading that a green figure is a Picks row and points to its warning.
- My window was mine alone.

Worse:

- A day's skew is -0.8 to -1.9 in every period, against the stock's -0.47.
- The longer smiles have lost curvature: 10-delta risk reversal and butterfly low from Dec 11 on.
- Far puts -0.33 of a spread, from -0.20.
- The stock's own count after big days is gone from the screen, so the +0% after a rally cannot
  be checked.
- The longest expiry is out by 0.47 of a spread, from 0.40.

Unchanged: far calls half a spread cheap; 68% inside; the two-day smile too flat at 25 delta; one
spread size per expiry.

## The ten things that look least realistic, worst first

1. From Dec 11 on the model's smiles are close to straight lines: curvature low at both deltas (Jan 15 25-delta butterfly 0.2 to 0.2 against 0.4 to 0.4; Dec 18 10-delta 1.5 to 1.9 against 2.1 to 2.2) and the whole move's excess kurtosis only 1.7 to 2.2 at 16 to 41 days (`shots/169.png`, `shots/168.png`).
2. Both far wings too cheap: "far puts (27) -0.33 ... far calls (11) -0.52" of a spread; Jan 15 430 call 0.020 / 0.048 against 0.070 / 0.250, unmoved in five rounds; Dec 11 300 put 0.409 / 0.612 against 0.53 / 0.79 (`shots/170.png`, `shots/172.png`, `shots/176.png`).
3. A day's skew is -0.76 to -1.92 in every period against the stock's -0.47 and +0.30: the slope the fit can no longer get from the volatility rule has gone into the shape of each day.
4. After a rally the model's volatility does nothing (+0%), and the stock's own count that said otherwise in rounds 7 and 8 (+48% the next day) is no longer on the screen to check it against.
5. The fit does not close in: 68% inside, 52% and 56% for the two longest expiries, the longest out by 0.47 of a spread and drifting further.
6. The model's spread knows the expiry and the strike, not the contract: no wider for a hard-to-leave contract, 0.24 in the money where the market shows 3.25, and the two shortest expiries at 58% and 64% of the market's width.
7. The same charge on the buy side and the sell side of every contract ("0.016 a side"), where being short and being long are different risks.
8. The two-day smile: 25-delta risk reversal 4.7 to 5.0 against 5.5 to 6.6, and 10-delta butterfly 2.3 to 2.6 against 1.6.
9. The typical path's volatility falls to 0.75 of its start in two months, as if today's 25% were a high for AAPL.
10. The hedge sits 8 to 9 deltas from Black on three-week options (+0.52 against +0.60, -0.34 against -0.25), the far end of "close" (`shots/175.png`).
