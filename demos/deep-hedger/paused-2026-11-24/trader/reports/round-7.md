# Round 7: is what the model shows realistic for AAPL? Third look, now against AAPL's own history

One sitting, about 20 minutes at the screen, at http://127.0.0.1:9060/deep-hedger/. AAPL at
$349.17, the close of Thu Nov 19, 208 contracts, 8 expiries from 2 to 41 business days. One fit,
paused at iteration 860: "inside the market's bid and ask: 68% of the model's bids and asks (the
others out by 0.31 of a spread), 95% of its break-evens." Everything is read from that one paused
fit. Realism only.

Not done this round: Table, Picks and Internals were not opened, and I hovered no single strikes
on the Chain. The wings beyond 10 delta are judged from the Fit tab's one line alone.

The model itself has changed this time, not only the screen: volatility now reacts less and lasts
longer, and the model's forward is the market's. And the Stock tab now shows AAPL's own history,
which proves one of my round 5 and 6 judgements wrong; I say where below.

Verdicts:

| item | verdict | since round 6 |
|---|---|---|
| The stock's moves | off: size, skew and the volatility paths now realistic; days' tails too thin against history, no reaction to rallies, and a day's distribution with a strange shape | much changed, mostly better |
| Smile and term structure | realistic to 10 delta; beyond it too cheap on both wings | wings a little worse |
| The hedge | realistic; leans further from Black than before | call hedge now 10 deltas under Black |
| The spreads | realistic across strikes; arranged across expiries | unchanged |
| The fit | settles, does not close in; forward now exact | forward fixed |

## 1. The stock's moves, against AAPL's history (Stock tab, `shots/148.png`)

The table, with two new grey rows for the stock itself:

| period ends | day | vol, a day | a year | skewness | excess kurtosis | clustering | vol to expiry | skewness | excess kurtosis |
|---|---|---|---|---|---|---|---|---|---|
| Nov 23 | 2 | 2.02% | 32.0% | -0.84 | 1.5 | 0.20 | 32.3% | -1.01 | 2.7 |
| Nov 25 | 4 | 1.71% | 27.2% | -1.41 | 3.3 | 0.19 | 31.3% | -1.19 | 2.7 |
| Nov 30 | 7 | 1.46% | 23.2% | -0.14 | 2.3 | 0.20 | 27.5% | -1.15 | 2.7 |
| Dec 02 | 9 | 1.84% | 29.2% | -0.32 | 2.7 | 0.17 | 28.8% | -1.06 | 2.2 |
| Dec 11 | 16 | 1.67% | 26.5% | -0.17 | 2.6 | 0.25 | 26.6% | -1.14 | 2.7 |
| Dec 18 | 21 | 1.66% | 26.3% | -0.01 | 1.5 | 0.29 | 26.2% | -1.26 | 3.7 |
| Dec 31 | 30 | 1.54% | 24.4% | +0.07 | 0.9 | 0.28 | 24.9% | -1.22 | 3.5 |
| Jan 15 | 41 | 1.64% | 26.0% | -0.26 | -0.2 | 0.43 | 25.1% | -1.39 | 4.8 |
| AAPL itself, since Nov 24 2025 | 250 days | 1.57% | 25.0% | -0.47 | 3.4 | 0.09 | | | |
| AAPL itself, since Nov 22 2024 | 500 days | 1.82% | 28.9% | +0.30 | 10.0 | 0.28 | | | |

And in words on the screen:

- the model: "After a fall of two usual days' size, the next day's volatility is +36%; after such
  a rise, -4%. A burst of volatility is half gone in 15.2 days. The typical path's volatility on
  the last day: 0.86 of the start's".
- the stock: "AAPL itself since 2011: after a fall of more than two usual days' size (135 days)
  the next day's move is +54% against the 20 days before, +37% five days later and +53% twenty
  days later; after such a rise (151 days) +48%, +43% and +12%."

Item by item:

- **Size of a day: realistic.** 1.46% to 2.02% against the stock's 1.57% and 1.82%; 23% to 32% a
  year against 25.0% and 28.9%.
- **Skew of a day: realistic now.** -0.84, -1.41 for the first two short periods, then -0.14,
  -0.32, -0.17, -0.01, +0.07, -0.26. No more periods with clearly positive skew. And the history
  rows teach me something: AAPL's own figure is -0.47 over one year and +0.30 over two. My round
  5 and 6 demand for "a small negative number throughout" was stricter than the stock itself.
  The model's first two periods, at -0.84 and -1.41, are steeper than either year of history;
  the screen says why that is allowed ("options are priced for what may come and for the risk of
  it, so a steeper skew and fatter tails than history's are usual") and I agree.
- **Tails of a day: off, too thin, and thinning with time.** Excess kurtosis 1.5, 3.3, 2.3, 2.7,
  2.6, 1.5, 0.9, -0.2 against the stock's 3.4 and 10.0. Only one period reaches the calmer year
  of history; the last period, days 31 to 41, has thinner tails than a normal distribution. By
  the screen's own sentence, option-fitted tails should be fatter than history's, not thinner.
  In round 6 these were 3.3 to 6.3; the change to the volatility process has cost the days their
  tails.
- **The reaction to a fall: I was wrong in rounds 5 and 6, and the model is now, if anything,
  mild.** I called +67% "several times too strong" and put AAPL at a tenth to a quarter. The
  screen's count over 135 such days since 2011 is +54% the next day. The model is now at +36%.
  That is within reach of the stock; the earlier +67% was closer to it than my guess was.
- **How long it lasts: better, still short of the stock.** Half gone in 15.2 days, where round 6
  had 6.5. But the stock after a fall is still +37% five days later and +53% twenty days later:
  no fading at all in a month. The model at twenty days would be near +15%.
- **The reaction to a rise: off, wrong sign against history.** Model: -4% after a rise of two
  usual days. Stock: +48% the next day, +43% after five days, +12% after twenty. In AAPL any big
  day, up or down, is followed by big days; the difference between falls and rises is in how
  long it lasts (twenty days on: +53% against +12%), not in the next day. The model has it the
  other way: all of the reaction on falls, none on rises. This is the old "leverage effect"
  picture of an index; AAPL's big up days are news days too.
- **Clustering: realistic, high at the end.** 0.17 to 0.29 against the stock's 0.09 and 0.28;
  the last period's 0.43 is above both.
- **The volatility paths (right-hand plot): realistic now.** The saw of rounds 5 and 6 is gone.
  One path starts a burst near 3.9 times the start and decays over two to three weeks; most
  wander between 0.5 and 2; the median slides from 1 to 0.86. That is what a month of AAPL's
  volatility looks like.
- **The fan of paths (middle plot): realistic.** The 10 lowest end about 0.60 to 0.78 of the
  forward at 41 days, the 10 highest about 1.20 to 1.35.
- **The move to expiry.** Volatility 25% to 32%, skewness -1.0 to -1.4, excess kurtosis 2.2 to
  4.8. Skew that steep at every horizon matches a 5 to 6 point risk reversal. The kurtosis to
  expiry rises with the horizon (2.7 at 16 days, 4.8 at 41) while the days' own kurtosis falls
  to nothing: the long-dated tails are made entirely by volatility bursts, none by big single
  days.
- **Mean of a day**, -0.02 to -3.66 bp, negative in every period. With the forward now held,
  that is about what a log return must show at 1.6% a day. Fine. (The stock's own +9.44 and
  +8.26 bp are its drift, which options do not price.)
- **The picture of one day's move (left-hand plot): this I cannot believe.** In round 6 the
  lines were single sharp peaks with wide shoulders. Now most periods show two narrow needles,
  one about half a percent below zero and one about half a percent above, standing on a low
  table that runs from about -1.5% to +1.5%; the top of the scale is 124 where it was 52. Under
  the pointer at the centre: "move -0.0108%, density 73.2". A stock's day does not have two
  favourite sizes with a dip between them. Nothing in the text mentions it. Either the model's
  day really is built so, which would be completely wrong as a description of AAPL even though
  the moments above come out passable, or the plot is drawing its building blocks and not the
  distribution; from the screen I cannot tell. The text also promises a grey line for the stock
  on this plot ("to set beside the model's line above it"); I could not find one.

## 2. The smile and the term structure (Smile, `shots/149.png`; Fit's region line, `shots/150.png`)

| expiry | at the money | model's | 25-delta risk reversal | model's | 25-delta butterfly | model's | 10-delta risk reversal | model's | 10-delta butterfly | model's |
|---|---|---|---|---|---|---|---|---|---|---|
| Nov 23 | 24.9 to 26.1 | 25.1 to 26.1 | 5.5 to 6.6 | **4.8 to 5.1** | 0.7 to 1.3 | 0.6 to 0.7 | 8.5 to 9.2 | 8.4 to 8.9 | 1.6 to 1.6 | 1.6 to 1.9 |
| Nov 25 | 26.4 to 29.5 | 26.6 to 28.0 | 5.5 to 6.4 | 5.6 to 6.1 | -1.0 to 0.0 | **0.4 to 0.5** | 10.8 to 11.6 | 10.8 to 12.1 | 0.4 to 1.8 | 1.7 to 2.4 |
| Nov 30 | 22.6 to 25.2 | 22.6 to 25.5 | 4.1 to 5.8 | 4.5 to 5.5 | 0.7 to 0.9 | 0.4 to 0.6 | 8.3 to 12.6 | 8.8 to 11.0 | 0.6 to 2.8 | 1.2 to 2.4 |
| Dec 02 | 24.2 to 26.6 | 23.4 to 27.4 | 3.5 to 6.2 | 4.5 to 6.1 | -0.8 to 0.6 | 0.3 to 0.6 | 9.1 to 12.8 | 8.6 to 12.2 | -0.9 to 3.5 | 1.0 to 2.8 |
| Dec 11 | 24.5 to 26.0 | 24.6 to 26.0 | 5.2 to 6.3 | 5.3 to 5.9 | 0.5 to 0.6 | 0.4 to 0.5 | 11.5 to 13.2 | 10.3 to 11.6 | 1.8 to 2.8 | 1.5 to 2.1 |
| Dec 18 | 24.6 to 25.5 | 24.7 to 25.5 | 5.4 to 5.8 | 5.4 to 5.8 | 0.3 to 0.4 | 0.4 to 0.4 | 11.0 to 12.1 | 10.7 to 11.5 | 2.1 to 2.2 | 1.6 to 2.0 |
| Dec 31 | 23.4 to 24.6 | 23.3 to 25.4 | 5.2 to 6.2 | 5.0 to 5.8 | 0.1 to 1.2 | 0.2 to 0.4 | 11.3 to 11.6 | 9.5 to 11.7 | 1.2 to 2.3 | 1.0 to 2.0 |
| Jan 15 | 23.8 to 24.6 | 24.0 to 24.7 | 5.2 to 5.4 | 5.2 to 5.5 | 0.4 to 0.4 | 0.2 to 0.2 | 10.4 to 10.5 | 10.1 to 10.7 | 1.4 to 1.6 | 1.1 to 1.4 |

(Bold: red on the screen.)

- **Level and term structure: realistic.** Inside the market at every expiry.
- **Slope: realistic.** 25-delta risk reversal inside the market in seven expiries; Nov 23 is
  red at 4.8 to 5.1 against 5.5 to 6.6, closer than round 6's 4.1 to 4.3.
- **The two-day smile is no longer flat-bottomed.** Nov 23 butterfly 0.6 to 0.7 against 0.7 to
  1.3, where round 6 had none. Round 6's item 6 is mostly gone.
- **Curvature: a shade low throughout, and that is the tails again.** At 25 delta the model is
  at or under the market's low edge in Nov 30, Dec 11, Dec 31 and Jan 15 (0.2 to 0.2 against 0.4
  to 0.4). At 10 delta it is under in Dec 18 (1.6 to 2.0 against 2.1 to 2.2) and Jan 15 (1.1 to
  1.4 against 1.4 to 1.6), the two tight monthly expiries that are the real test. None is red,
  because the misses are a quarter point or less. They all lean the same way.
- **Beyond 10 delta: off, and a little worse.** Fit tab: "far puts (26) -0.25, near puts (41)
  +0.04, near calls (38) +0.03, far calls (10) -0.55" of a market spread; round 6 had -0.21 and
  -0.44. Near the money the model is on the market's middle. In the far wings it is cheap, the
  far calls by more than half a spread. This is the same finding as the thin day-tails and the
  absent reaction to rallies: not enough big days, and nothing that makes a rally feed on itself.

## 3. The hedge (Hedge, `shots/151.png`): realistic

Dec 11, 16 business days:

| sold | stock held now | Black | 1% lower | 1% higher | risk left |
|---|---|---|---|---|---|
| 345 call | +0.50 | +0.60 | +0.47 (Black +0.54) | about +0.56 (Black +0.66; partly overprinted) | 23% |
| 335 put | -0.34 | -0.25 | -0.42 (Black -0.30) | -0.26 (Black -0.21) | 26% |
| 390 call | +0.00 | +0.02 | +0.00 (Black +0.01) | +0.01 (Black +0.03) | 51% |

- **Against Black: realistic in direction, large in size.** Ten deltas under Black on the call
  (six in round 6) and nine more short on the put. With volatility now staying up for weeks
  after a fall, a bigger lean than before is consistent. It is more than I would do; given what
  the history rows say about AAPL after falls, I am less sure than I was that I am the one who
  is right.
- **As the stock moves: realistic, and lopsided the right way.** The put's hedge moves 8 deltas
  for 1% either way against Black's 5: more gamma than Black on the downside, which is what a
  skew means. The call moves 3 deltas down and about 6 up.
- **As expiry nears: realistic.** Paths end at 1 or 0, -1 or 0. One far-call path is hedged from
  nothing to nearly 1 over the second week as the stock runs to the strike.
- **The far call** still starts at +0.00 against Black's +0.02, risk left 51%.
- **The screen:** "risk left" now has its own line and can be read. The "1% higher" figure of the
  first panel is still partly overprinted by the panel's scale.

### The explanation about greeks: does it make sense to a trader now? Yes

The Hedge tab now says: "No vega and no theta, and nothing on this screen that does their job."
Then, for vega: "Vega answers what a price does if the market's volatility rises a point. This
model has no volatility to raise: it has paths, fitted to today's quotes. Were the market's
volatility a point higher, the quotes would be other quotes and the fit to them another fit; one
fit cannot say what the next would give. ... Vega's use, setting one option against another, is
done in this model by how two contracts' hedged results move together across the paths; the screen
does not show that yet." For theta: "The model prices a contract held and hedged from today to its
expiry; it does not make tomorrow's price of the same contract, so it has no difference of the two
to show, and the same strike at the next expiry is a calendar spread, not decay." And: "Risk left
and worst 1 in 20 are what the stock cannot hedge away: the model's measure of what is left, not a
vega."

- It no longer offers substitutes that are not substitutes. Both of my round 6 objections are
  taken, in nearly my words.
- The vega part is sound as a trader hears it: this is a model you refit, not one you bump, and
  the honest vega is the difference between two fits. I would still say that a second fit to the
  same quotes with every volatility a point higher is something that could be done and shown;
  the text says "one fit cannot say", which is true and stops short of saying two could.
- "How two contracts' hedged results move together across the paths" is the right idea for
  setting one option against another, and "the screen does not show that yet" is fair.
- The theta part is the plainer of the two and I accept it as a statement of what the model is:
  a price for holding to expiry. It leaves a trader without a number he uses every day, and it
  says so.
- One caution for whoever reads it cold: it is twelve lines of small type under "more".

## 4. The spreads (Fit, `shots/150.png`): realistic across strikes; arranged across expiries

I did not open the Table or Internals this round, so this is from the Fit tab only.

- Out of the money, market then model, by expiry: 0.132 / 0.078, 0.258 / 0.164, 0.449 / 0.456,
  0.618 / 0.698, 0.319 / 0.317, 0.195 / 0.202, 0.698 / 0.692, 0.254 / 0.258. As the tab says,
  "the match is arranged, not found". No evidence either way; unchanged.
- The two shortest expiries still come out at about 60% of the market's width.
- In the money 2.488 against 0.329; as before I think the model is the realistic side.
- Across strikes I have nothing new; rounds 5 and 6 found the shape realistic.

## 5. The fit (Fit, `shots/150.png`): settles, does not close in

- **Settles:** by about iteration 150; the status went to "No longer improving" and the two
  lines on the right-hand plot are flat to 840.
- **Closing in: no.** 68% inside, out by 0.31; by expiry 79%, 83%, 75%, 67%, 71%, 63%, 52%, 50%.
  Three points better overall than rounds 3 to 6 (65% to 67%), which is inside what I have seen
  between fits. The near expiries improved (71% to 79%, 73% to 83%); the two longest did not (52%
  and 50%).
- **Further out when it is out:** "out by" is 0.31 against 0.26, and 0.38 for Nov 23, 0.37 for
  Dec 18, 0.41 for Jan 15.
- **The forward: fixed.** Model's forward equals the market's at every expiry, "(+0.00)", where
  round 6 had +0.04 to +0.16 on one side. Round 6's item 5 is gone.
- **The loss** falls from 1.83 to about 0.3 and then saws between 0.16 and 0.45, with the last
  third of the run no lower than the middle.
- **What the figures tell me:** the same as the Smile tab and the Stock tab, from a third angle.
  The body is on the market; the wings are cheap; more fitting does not move it. This model, as
  built, has gone as far as it goes on this chain.

## Does the screen let me judge the model against the stock itself?

Yes, for the first time. The two grey rows and the sentence on what AAPL did after big days are
exactly the comparison I asked for, and they corrected me on the size of the reaction to a fall.
The screen is also careful about what the comparison means: "They are no input of the model ...
they are there for the eye. A law fitted to option prices need not have the past's moments".

Still missing for that judgement:

- The stock's line on the left-hand plot, which the text mentions and I could not see.
- The stock's figures by the model's own measure. The model is described by "after a fall of
  two usual days' size, the next day's volatility is +36%"; the stock by "after a fall of more
  than two usual days' size ... the next day's move is +54% against the 20 days before". Two
  different yardsticks; I compared them as best I could.
- How the stock's moments vary from year to year. 3.4 and 10.0 for kurtosis, -0.47 and +0.30
  for skew, from two overlapping windows, tell me that one big day decides the figure. A row per
  year, or the figure without the largest day, would say what "AAPL's kurtosis" is.
- The stock's own moves over 2, 16 and 41 days, to set beside "vol to expiry, skewness, excess
  kurtosis".
- What the market's smile implies for those three, beside the model's.
- The wings beyond 10 delta on the Smile tab.
- An explanation of the twin needles on the day's distribution.

## Better and worse since round 6

Better:

- AAPL's own history on the Stock tab, with a fair statement of what it can and cannot prove.
- Volatility that lasts: half gone in 15.2 days, and paths that look like volatility.
- The day-skew no longer flips to clearly positive.
- The model's forward is the market's.
- The two-day smile has a curve.
- The greeks text is right and no longer oversells.
- "risk left" readable on the Hedge plots.

Worse:

- The days' tails: excess kurtosis down from 3.3 to 6.3 in round 6 to 0.9 to 3.3 now, -0.2 in
  the last period, against history's 3.4 and 10.0.
- The far wings: -0.25 and -0.55 of a spread, from -0.21 and -0.44.
- The picture of a day's move has grown two needles and no explanation.
- "Out by" 0.31 from 0.26.
- With "more" open, the Stock tab now has nine lines of small type above the plots.

Unchanged: no reaction to rallies; spreads across expiries arranged; the two longest expiries half
inside; the far call unhedged at the start.

## The ten things that look least realistic, worst first

1. The picture of one day's move: two narrow needles about half a percent either side of zero on a low table, in most periods, where a stock's day has one peak; unexplained on the screen (`shots/148.png`).
2. No reaction to a rally: the model's volatility is -4% after a rise of two usual days, where AAPL's next day is +48% after such a rise, +43% five days on.
3. The days' tails are too thin and thin out with time: excess kurtosis 1.5, 3.3, 2.3, 2.7, 2.6, 1.5, 0.9, -0.2 against the stock's 3.4 and 10.0.
4. Both far wings too cheap, and more so than last round: "far puts -0.25 ... far calls -0.55" of a spread (`shots/150.png`).
5. After a fall the stock's volatility is still +53% twenty days later; the model's +36% is half gone in 15.2 days.
6. The fit does not close in: 68% inside overall, 52% and 50% for the two longest expiries, out by 0.41 of a spread in the longest.
7. Curvature near the money a shade low in the tight expiries: Jan 15 25-delta butterfly 0.2 to 0.2 against 0.4 to 0.4, 10-delta 1.1 to 1.4 against 1.4 to 1.6 (`shots/149.png`).
8. Spreads across expiries are arranged to the market, so untested, and the two shortest come out at about 60% of the market's width (0.078 against 0.132).
9. The hedge leans ten deltas from Black on a three-week call (+0.50 against +0.60) and nine on the put; the far call starts with no stock (+0.00 against +0.02) (`shots/151.png`).
10. The last period, days 31 to 41, stands apart: clustering 0.43 against 0.17 to 0.29 elsewhere and the stock's 0.09 to 0.28, with the thinnest tails of all.
