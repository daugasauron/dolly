# Deep hedger

An option-pricing model in which a contract's bid and ask are what hedging its
two sides costs, fitted to a live option chain in Mojo kernels on WebGPU. The
model, its assumptions and where they come from: [THEORY.md](THEORY.md).

## Images

- `deep-hedger`: a shell with `dh-gui` in front of it: load a chain, fit, watch the model's bids and asks against the market's. Requires WebGPU.
- `deep-hedger-build`: the package that holds the build of `dh-fit` and `dh-gui`.

## Using it

Open `/deep-hedger/`. **Load quotes** (or Enter in the symbol's field) fetches
AAPL's chain; the line under the buttons then says what is shown: the symbol,
the stock's price, when the quotes are from and how old they are. **Fit**
starts `dh-fit` on it. A fit has no last iteration: it runs on fresh paths
every iteration, so its numbers move with each report. **Pause** holds it at
its next report: every tab then stays still, and a contract selected is still
hedged for the Hedge tab, from that report. **Resume** goes on; **Start over**
throws the fit away for a new one. **Quit** leaves the shell. The next line is
the fit's state: the iteration, the share of the model's bids and asks inside
the market's and how far the others lie outside, the share of its break-evens
inside, and whether the loss still falls.

The tabs use one vocabulary. Each begins with a line or two on what it
answers; the **more** button before them opens its definitions under them.

| Word | Meaning |
| --- | --- |
| market bid, market ask | the chain's quotes |
| break-even | the price at which a trade, hedged to expiry, gains nothing on average over the model's paths: one to buy, one to sell |
| model bid, model ask | the break-even to buy less a charge for the risk, the break-even to sell plus it; the charge is the nearest closure's (Internals) |
| inside | a model quote between the market's bid and ask |
| risk, risk left | one standard deviation of a hedged trade's result; that as a share of the unhedged trade's |
| noise | one standard error of an average over the model's paths: what the average moves by from one report to the next |
| worst 1 in 20 | the mean result of the worst twentieth of the paths |
| sell at bid, buy at ask | a trade at the market's price, hedged to expiry by the model |

A model bid that would be under zero is shown as `none`: the charge is more
than the break-even, and the model would not bid. One meaning a colour: grey is the market; blue the bid's side (the model's
bid, a sale at the market's bid); orange the ask's side (the model's ask, a
purchase at the market's ask); green a gain; red a failure. Closures, periods
and paths take three other colours. A date is `Dec 11`, a contract
`Dec 11 300 call`, money is dollars a share (a listed contract is 100), strikes
are in dollars on every axis (spaced by their logarithm), volatility is in
percent.

A click on a contract selects it, on any tab: a bar or a circle of a plot, a
row of a table. Up to three are selected, named under the buttons and marked
on every tab; `dh-fit` hedges them from its next report, for the Hedge tab.
Under the pointer a contract shows its numbers in the same box everywhere,
and any other plot the values at the pointer.

The model has no vega and no theta, and the Table and Hedge tabs say so
where a trader looks for them, with the reason under **more**: it has no
volatility to raise, only paths fitted to today's quotes, and it makes no price
for tomorrow (THEORY.md, section 8). Nothing on the screen stands for them:
the risk left and the worst 1 in 20 are what the stock cannot hedge, not a
vega. Black's volatility and Black's delta are shown as Black's, to compare
with.

An average result (of a sale at the bid, of a purchase at the ask) is one
number on every tab: the report's, the mean over its twenty iterations'
batches of paths, with that mean's noise. The Hedge tab's histogram is the
last of those batches.

- **Chain**: is the model where the market is? For each expiry its calls and
  its puts: a market quote is a bar from bid to ask, the model's bid and ask
  are lines, as implied volatility or as price on a logarithmic scale. The
  volatility is Black's at the forward the quotes imply; the model has none.
  All expiries, or one alone.
- **Smile**: is the model's smile the market's? For each expiry what a trader
  reads off a smile, from the bids to the asks, the market's beside the
  model's: the volatility at the money, the risk reversal and the butterfly at
  25 and at 10 delta (Black's deltas at each curve's own volatility), red
  where the model's range lies outside the market's by more than a quarter of
  a point; and the level and the slope by expiry as plots.
- **Table**: every contract's market and model quotes, which of the model's
  are inside, the hedge's cost, the risk left, and the result of buying at
  the ask or selling at the bid, hedged: its average and its worst 1 in 20.
  A click on a header sorts; the expiries are all or one.
- **Picks**: where the model disagrees with the market, and the tab's first
  words say that this is no edge: an out-of-the-money contract whose bid is
  over the break-even to sell, or whose ask is under the break-even to buy, is
  a contract the fit misses. Each with the average gain, in dollars and in
  basis points of the forward, the risk, the gain's noise, in how many of the
  last ten reports it was there, and whether the strike is within 1.5
  standard deviations of the forward; a gain within twice its noise is faint.
  Under it what such trades did on AAPL's history,
  [`backtest.tsv`](backtest.tsv), which the image carries: they lost.
- **Hedge**: what the hedger does, the part of the model no quote shows, for
  the selected contracts, or else three calls of the middle expiry (its
  lowest strike, the one nearest the forward, its highest). Above, the stock
  it holds from each day, short one, along twelve of the Stock tab's paths:
  from zero to one against a call, from minus one to zero against a put; the
  title has the holding now and the Black delta at the market's middle
  beside it, and under it what the hedger would hold were the stock 1% lower
  or higher today, again beside Black's, and the risk left. Below, as histograms over the last
  batch's paths, what selling the contract at the market's bid, or buying it
  at the market's ask, and hedging to expiry came to, with the report's
  average and its noise.
- **Stock**: the model's law of the stock. The density of a day's move in
  each period between expiries; paths, 28 as they come and the batch's ten
  lowest and ten highest; the volatility by day of the 28 as they come, with
  their median; what the volatility state does, in a trader's words (what a
  fall does to the next day's volatility, how long a burst lasts, where the
  typical path ends), and that those numbers are the stock's own past and not
  the quotes'; the batch's days by period (volatility, skewness, excess
  kurtosis, and how a day's size goes with the day before's); the same
  moments of the stock's whole move from today to each expiry (`DH whole`);
  and under them, in grey, the stock's own days of the last one and two
  years, counted the same way; over the plots, in grey, how the stock's own
  moves answered a large fall and a large rise over the last fifteen years. Those are for the eye: the model sees nothing
  of the past (THEORY.md, decision 1), and a law fitted to option prices need
  not have the past's moments.
- **Fit**: by expiry, the forward the quotes imply and the one the model's
  own prices imply by the same put-call parity, the share
  of the model's bids and asks inside the market's and how far the others lie
  outside, in market spreads (what the fit's loss is of), the share of its
  break-evens inside, the market's mean spread and the model's, out of the
  money and in it apart, the hedge's cost and the risk left; where the model
  is off and which way (its middle less the market's, in spreads, for far
  puts, near puts, near calls and far calls); and by iteration the loss and
  the two shares inside.
- **Internals**, for whoever works on the model, in two tabs of its own:
  - **Spreads**: how the charge for risk is set from the market's spreads
    (THEORY.md, section 4). For each expiry, the market's spread of every
    contract and the model's under each of the three closures, each with the
    floor every contract pays and its one number for the expiry; and beside
    it the days of the hedged risk each market spread pays for.
  - **Network**: what the fit holds at its last
  report, a cell a number: the hedger's weights and offsets by layer, the
  law's weights by period and kernel (as the probabilities its logits give, a
  period's summing to one: the logits themselves are large and negative away
  from the middle, and a grid of them is one colour; the logit is under the
  pointer); and beside each value
  Adam's mean of its gradient, the root of Adam's mean of the gradient's
  square, and their ratio, which times the learning rate is the step Adam
  takes. Each grid has its own scale, shown under it; the number of a cell is
  under the pointer. `dh-fit` writes these numbers with each report (three
  `DH net` lines for each of the three).

**stock cost** is what a stock trade pays, in basis points of its value: it is
typed, the feed having no quote of the stock. **paths** is the batch. Changing
one takes effect at the next **Fit**, which starts again, with another seed.

## Data

`api.marketdata.app/v1/options/chain/SYMBOL/`, one request for the contracts
of the next 100 days, fetched by `curl` through the HTTP broker: the service
answers any origin (`access-control-allow-origin: *`). Without a token it
serves AAPL alone, with the last session's quotes; a token typed into the GUI
is sent as the request's `Authorization` header to that host and kept nowhere.
Yahoo, Cboe and Nasdaq serve chains too, without that header, so a page
cannot read them.

A second request, once a chain is loaded, fetches the stock's daily closes of
the last fifteen years from the same service
(`/v1/stocks/candles/D/SYMBOL/`): how volatility clusters is read off them,
and Fit waits for them; the Stock tab's grey rows are theirs too. Without a
token it answers for AAPL as the chain does.

Of the chain `dh-gui` keeps expiries 2 to 64 business days out (weekdays: it
has no holiday calendar), at most 8 of them, strikes within a band around the
forward that widens with the square root of time, at most 13 calls and 13
puts an expiry, in the money as well, and no quote with a bid under three
cents. An in-the-money put is left out when early exercise, which the model
does not price, can be worth more than half its band (THEORY.md, conflict 6).

## The fit

`dh-fit` keeps the parameters on the host with their Adam moments: the
generator's kernel weights (49 an interval) and the hedger's network (7 inputs, 16 and 16 units, one position:
417 numbers). The volatility state's three numbers are not among them: dh-gui
reads them off the stock's own daily closes by likelihood (THEORY.md, the path
law), writes them into the chain file with the stock's usual day, and dh-fit
holds them. A fit starts from a normal law at that usual day in every
interval and a random hedger, never from stored ones and from no quote.
Everything else of an iteration is these kernels:

| Kernel | A thread is | It makes |
| --- | --- | --- |
| `simulate` | a path | each day's shock, the day's law at a hashed uniform number, times the path's scale, less the logarithm of the day's mean move at that scale (the stock is a martingale in forward units); the scale's next state; paths in antithetic pairs |
| `roll` | a path and an eighth of the books | each book hedged day by day to its expiry: its residual, its costs, and what the hedge had gained before each of ten check days |
| `quote` | a contract | the mean and the deviation of its two books' residuals: the two middles, the generator's loss, the hedger's |
| `adjoint` | as `roll` | backward through every day's position and the position it was decided from: the hedger's gradient; the loss's derivative by the path's levels and by each day's mean move |
| `sum_gradient`, `return_adjoint`, `law_gradient` | a parameter, a path, a kernel weight | a path's backward pass through its days and its state; the gradients, summed in a fixed order |
| `carry` | a book and a check day, at each report | the variance the book's cost-to-go from that day still has, given the day's stock and volatility state |

From `carry`'s numbers the host reads, at each report, what the market's
spreads imply under each closure.

The backward pass is written by hand, as the forward is; nothing is
differentiated automatically. At each report `dh-fit` reads the contracts
`dh-gui` selected (`/tmp/dh/chain.txt.shown`) and writes their hedges; while
`/tmp/dh/chain.txt.hold` exists it waits after a report (`DH held`), and
answers a changed selection from that report's batch. With a contract's hedges
goes `DH move`: what the hedger would hold today were the stock 1% lower, as
it is, 1% higher. `dh-fit` also runs alone, on a chain as `dh-gui`
writes it (`/tmp/dh/chain.txt`; the format is in `dh-fit.mojo`):

```sh
dh-fit /tmp/dh/chain.txt 1024 1          # fit: reports on stdout every 20 iterations, until killed
dh-fit check /tmp/dh/chain.txt 256 200   # the ledger beside the host's, every gradient beside its difference
dh-fit time /tmp/dh/chain.txt 1024       # seconds of an iteration's parts
```

## What was measured

**The code** (an RTX 5070, Chrome 156 and Firefox 159; the browser test below).
`dh-fit check`: for a hedger that holds one constant position the kernels'
values and the host's own mean over the kernels' paths agree to 2e-5, and
every gradient agrees with its central difference to a few percent of its
section's largest. An iteration of 1,024 paths on 208 contracts takes about a
third of a second, two a second with `dh-gui` drawing beside it. The Network
tab's lines cost 1.75 ms a report, 0.03% of the fit.

**One fit of AAPL's chain, read closely** (the close of 2026-11-19, 208
contracts, 1,000 iterations of 1,024 paths in Chrome on the RTX 5070; the
fit's whole output taken out of the session and counted, last ten reports;
`tasks/20261121-050345-dh-41` has the tables). The loss is of the model's
bids and asks, which carry the closure's charge: 66% of them lie between the
market's bid and ask, and the others are outside by a fifth of a market
spread (median). Out of the money within 1.5 standard deviations of the
forward the model's spread is as wide as the market's (0.43 dollars both, the
closure's number being set so), its bid is under the market's by 0.12 of a
spread on average and its ask over it by 0.13: centred, and as near as two
quotes of that width come. Beyond 1.5 deviations the bid is under by 0.33 and
the ask over by 0.12: the model prices far options under the market, its
break-evens a quarter of the way up the market's band where they are at its
middle nearer the money; the picks, sales of far options at the bid, come
from there. In the money the market's spread is 2.49 dollars and the model's
0.34, about what it is out of the money: the closing quotes of in-the-money
contracts are seven times wider than the model's, and 95% of its quotes are
inside them. Without the charge, 96% of the break-evens are inside. A fit
three times as long (3,140 iterations) leaves every one of these numbers where
it was, and one of four times the paths (4,096) moves the far break-evens
from 0.27 to 0.34 of the band: the far wings are where this model stands, not
an unfinished fit. Read as a trader reads a smile (level, risk reversal, butterfly, each from
the bids' curve to the asks'; the long fit, volatilities on business time),
the model's ranges overlap the market's or lie within two tenths of a point
of them at 25 and at 10 delta for every expiry of 7 days and more (at 41
days: 23.5 to 24.1 at the money against the market's 23.4 to 24.1, a 10-delta
risk reversal of 9.9 to 10.4 against 10.2 to 10.3). The 2-day expiry is too
flat: a 25-delta risk reversal of 4.9 to 5.1 against 6.4 to 7.8, a butterfly
of -0.3 to -0.2 against 0.8 to 1.5. What else it misses lies beyond 10 delta.
With the law's mean free, as it was until 2026-11-21, the model's forward was
not the quotes': by parity of its own break-evens it was 14 to 21 cents (4 to
6 bp) over the quotes' forward for the four first expiries and 4 to 11 cents
after, the same at every strike of an expiry, and the fit lifted the calls
with it. The law's stock is now held to the forward the quotes imply by
put-call parity (THEORY.md, conflict 3; no rate, dividend or curve is
modelled): the model's forward is the quotes' to a tenth of a cent, the loss
on this chain 0.100 a contract for 0.093, the far calls a little lower in the
market's band. The other numbers of this section were measured before that. The volatility state settles within 320 iterations at a keep of 0.90 a day
(a burst half gone in 6.5 days) and +60% on the next day's volatility after a
fall of two usual sizes, -6% after a rise; the typical path's volatility stays
at 0.86 to 0.90 of the start's over the 41 days. Started at 0.90 the state stays there
(+53% after a fall of two usual sizes, the stock held to the forward); started
at 0.97 it settles at 0.956, half gone in 15 days, +39%; started at 0.99, at
0.977, 29 days, +31%; the loss a contract is 0.100, 0.104 and 0.106 and the
smile the same to a tenth of a point. The stock's own days of fifteen years
remember for a month and more and answer a fall of more than two sizes with
+55% the next day (a rise of that size with +40%, where the model has -3%):
the fit starts at 0.97 since 2026-11-21. Since 2026-11-22 a day's law is held
to a mean shock of zero and pays 0.1 of its relative entropy to the normal law
it starts as (THEORY.md, the path law): held to the forward and left to the
quotes alone it grew two needles of up to 0.30 of a day's mass each, at no
gain (0.104 a contract with them, 0.105 without; 67% inside both times). The
days' excess kurtosis by period, a mean of twenty reports, is then 1.5, 2.6,
2.5, 2.7, 3.3, 2.9, 2.8, 2.6 for 1.5, 3.4, 3.2, 3.2, 2.9, 2.0, 1.6, 0.2: the
late periods have their tails back.

Since 2026-11-22 the state's three numbers come from the stock's history and
not from the quotes (the owner's decision, THEORY.md, decision 34), and the
law starts at the stock's usual day and not at an implied volatility. On this
chain (`build/dh-ui-evidence/capture-level`, 1,300 iterations): the history's
numbers are a memory of 0.959 a day, 0.084 and -0.050, a usual day of 1.89%;
the loss a contract is 0.114 for 0.105, out of the money 0.203 for 0.188
(`capture-units`: a shock measured in its own period's days); 67%
of the model's bids and asks inside, as before; the next day's volatility
+22% after a fall of two usual days and 0% after a rise; a day's skewness
-0.7 to -1.8 by period. Every number of this section above this paragraph was
measured with the state fitted to the quotes. A pick is by its definition a
contract whose break-even
lies outside the market's band, so the picks are these misses; of 28 that
came or went between two reports, 26 had a gain under twice its noise.

**The model on AAPL's history** (THEORY.md, section 8, and
`tasks/20261118-140000-dh-39` have the tables, the commands and what was
checked for errors of the harness). Each fifth trading day from 2020-09 to
2025-10, a PyTorch reference of this model (not in the repository) was fitted
from that day's chain alone, on two seeds; its trades were entered at that
day's real bid or ask and carried to expiry on the closes that followed, the
stock hedged at half a basis point a trade. The rules were chosen on 2020-09
to 2022-12 (96 days) and 2023-01 to 2025-10 (118 days) was scored once.

- **The fit.** The model's value of a contract lies inside the market's band
  for 75% of the contracts in the first period and 66% in the second (62% and
  50% out of the money). It fits within 1.5 deviations of the forward and
  prices under the market beyond.
- **Picks did not hold up.** Among contracts within 1.5 deviations the best
  deal the model saw made nothing in the first period (+0.2 and -0.2 bp a
  trade on the two seeds) and lost in the second (-1.8 and -2.1). Among all
  out-of-the-money contracts it is the sale of far options: +1.5 and +1.4 bp
  in the first period, +1.6 and -0.1 in the second, with a loss of 31 and 75
  bp on the trade entered before the fall of April 2025.
- **The stock hedge is no better than a Black-Scholes delta** at the entry's
  implied volatility: it left 59 bp of deviation against the delta's 57 in the
  first period (216 unhedged), 82 against 76 in the second (177).
- **Hedging with other contracts did better than Black-Scholes.** A short
  straddle, hedged with holdings in the chain's other contracts chosen under
  the fitted law, bought at the ask and sold at the bid and held: 44 to 90 bp
  of deviation by expiry in the first period and 41 to 100 in the second,
  against 108 to 200 and 123 to 140 with a Black-Scholes vega hedge in the next
  expiry's straddle, and 130 to 204 with a delta alone. The model may use many
  contracts where the vega hedge uses one.

What a single chain's spreads imply under the closures of THEORY.md, section
4, was measured before the fill lag was removed (decision 9) and is in
`tasks/20261118-000000-dh-36`; it has not been measured again.

The test ([`test/`](test)) drives the image as a user does, the service's
answer being a lognormal chain of its own and 2,000 independent days of the
stock at a volatility of their own: Load quotes, Fit, Start over, a
contract selected in a plot of the Chain tab and one in a row of the Table
tab, 200 s of fitting, Pause, a third contract selected, Ctrl+C with the fit
paused, then the fit's numbers and `dh-fit check` in the shell. It passes in
Chrome 156 and in Firefox 159: 840 and 700 iterations in the 200 s, the loss
from 8.9 (the law starts at the stock's usual day, not the chain's) to 0.08
and 0.06, the volatility state the one the days give and unchanged by the
fit, the two selected contracts the ones the fit's
reports hedge, the third hedged from the paused fit's last report without
another iteration, 8% of the unhedged risk left, the Network tab's lines of
their sizes, the Picks tab's table in the image, forward and daily
deviation the chain's, every gradient at its difference. Software adapters
cannot run the test: headless Chrome's SwiftShader takes 25 s for what the GPU
does in 0.05 s, and its GPU process ends creating `adjoint`'s pipeline. So it
needs a GPU window: `DISPLAY=:N node demos/deep-hedger/test/deep-hedger-browser.mjs`.

## Key files

- [`THEORY.md`](THEORY.md): the problem, the owner's decisions with their sources, assumptions, theory, the conflicts as decided.
- [`dh-fit.mojo`](dh-fit.mojo): the kernels, the host loop, the gradient check.
- [`dh-gui.cpp`](dh-gui.cpp): the chain's selection and carry, and the plots.
- [`backtest.tsv`](backtest.tsv): the backtest's table, as the Picks tab shows it.
- [`test/`](test): the image in a browser.
