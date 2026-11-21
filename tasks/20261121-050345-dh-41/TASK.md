# Deep hedger: one GUI a trader finds their way through

- STATUS: OPEN
- PRIORITY: 140
- TAGS: dh,demo,0.1.9

The owner, 2026-11-21: "keep working on improving the deep hedger. Might be time to reconcile
the GUI a bit now. Use a separate 'trader agent' with no programming knowledge as a test user."
The brief: `work/briefs-2026-11-21/deep-hedger-ui.md`. Branch `feature/dh-ui`, from main
`2afb415aa`. The model and its numbers are not this task's subject.

## State (2026-11-21, 15:45: rounds 1 and 2 answered, round 3's build served)

Done: the harness, the audit, the reconciliation (round 0), and the trader's two reports
answered finding by finding (rounds 1 and 2, below), the second with a captured fit counted. The
browser test passes in Chrome 156 and Firefox 159 at `3f858f776`. The build for round 3 is
served on `http://127.0.0.1:9060/deep-hedger/` from `build/dh-ui-evidence/frozen-3` (unit
`dolly-dh-ui-serve`; `build/dh-ui-evidence/freeze.sh N` makes and serves a copy); what changed is
in `work/dh-trader/reports/round-3-build.md`. The round-1 build was also opened in Firefox 159
with WebGPU on its own (`build/dh-ui-evidence/firefox-1/`): every tab, a sort, three selected,
Pause. Left: the trader's round 3; the plain `npm run image` to widen `dist/dolly-images.mjs`
again before a merge (this tree's is narrowed to `deep-hedger,default`; its plan is all reuse).

## The test user's harness (outside git: `work/dh-trader/`)

`ui` (a shell line over `ui.mjs`) and `HOW.md`, the only text the trader gets. `ui open URL`
starts the user unit `dh-trader-ui`: `flock work/.slots/gpu.lock node ui.mjs daemon URL` under
a 12 GB cap, which starts `Xvfb :157` if none runs, Chrome with `demos/browser.mjs`'s
`gpuWindow` flags and a 1536x864 page, and answers the other commands on a socket until
`ui close` or 45 minutes. `look` is the page's screenshot, so a picture's pixel is the pointer's
coordinate. A click is a press and a release 120 ms apart after a move in steps: ImGui does not
take a press and release within one frame (the browser test found the same).
1536x864: the picture is not scaled down when a model reads it (1568 is the limit), so the
coordinates it reads are the page's.

## My own session through the harness (2026-11-21 14:08 to 14:13, the published 0.1.8 page)

`ui open https://slopshare.dev/v0.1.8/deep-hedger/` (9 min 17 s, of which 9 min waiting for the
GPU lock a recording held; the page itself is up in seconds), Load quotes (208 contracts, 8
expiries, quotes of 2026-11-19 21:00 UTC), Fit (2.6 iterations a second on "nvidia blackwell"),
the pointer on a plot, every tab, a Quotes row clicked and shown in Hedge two reports later,
scroll, drag, type, key, close: unit inactive, Xvfb gone, lock released. Pictures:
`work/dh-trader/shots/002.png` to `015.png`. Seen there, beyond the reading of the code:

- The state line changes its words between reports: "spreads as held to expiry, over 0.5
  cents" at iteration 100, "spreads as a chain of dealers, over 0.0 cents" at 180.
- Enter in the `symbol` field does not load; only the button does.
- At 1536x864 the Law tab's third title is cut ("a day's return is its shock times it"), and
  Spreads' second legend line ends at the window's edge.
- Hedge with one contract chosen is one plot the window's width; a two-day expiry's lines end
  mid-plot. The histograms carry unnamed grey upright lines (zero, and the bins' edges).
- Network fills two thirds of the window and Picks' table of eight rows keeps a fixed 42%:
  both leave a third of the window empty, while Quotes scrolls.

## The GUI as it is (0.1.8, `dh-gui.cpp` at `2afb415aa`)

Above the tabs: `symbol`, `marketdata.app token`, **Load quotes**, `stock cost, bp`, `paths`,
**Fit**/**Stop**, **Quit**; under them one line, the fit's state in orange and then the last
message in white. The tabs appear once a chain is loaded, in the order they were written:

| Tab | The question it answers | Drawn as | Pointer | Click |
|---|---|---|---|---|
| Volatility | are the model's bids and asks where the market's are, as implied volatility | a plot for each expiry's calls and each expiry's puts | the nearest contract's numbers | the plot's expiry alone, and back |
| Price | the same in currency | the same | the same | the same (one state for both tabs) |
| Spreads | what the market's spreads pay for, under three readings ("closures") | for each expiry a plot of half spreads and one of "days paid for", log10 | nothing | nothing |
| Law | what the model takes the stock to do | density, paths, scales; a sentence; a table by interval | nothing | nothing |
| Hedge | what the hedger does with one contract and what a hedged trade at the market's price came to | for three contracts the stock held by day, and a histogram of results | nothing | nothing (chosen in Quotes) |
| Quotes | every contract's numbers | a table of 15 columns | nothing | a row: the Hedge tab shows it from the next report, three at most |
| Fit | how good the fit is, by expiry and by iteration | a table of 13 columns, a paragraph, two plots | nothing | nothing |
| Network | what the parameters and Adam's moments are | grids of coloured cells | a cell's number | nothing |
| Picks | what the model would trade, and what such trades did on history | a table, then the backtest's table | nothing | nothing |

## Where the tabs disagree

**Names.** One number has several names, and one name several numbers.
- What a hedged short costs on average (`model[1]`): "replicating it costs ... short" (the plots'
  tooltip), "what manufacturing it costs on average" and "model's value" (Picks). "hedge cost"
  (Quotes, Fit) is another number, the hedge's trading costs.
- The model inside the market's bid and ask: "in band" (Quotes: `both`/`bid`/`ask`; Fit: a
  percentage), "in the market's bands" (the state line), "inside the market's" (Fit's text);
  the market's bid-to-ask is a "band", a "spread" and a "bar".
- What the hedge leaves: "risk left" (a share, Quotes and Fit), "the hedger leaves N% of the
  risk" (tooltip), "deviation" (Picks, in currency), "what the hedge leaves".
- The tail: "worst twentieth" (tooltip, Hedge), "worst 1/20" (Quotes: two columns of that one
  name), "the mean of its worst twentieth".
- A trade: "sold at the bid" / "sell at bid" / "sold at 3.10" / "short the Dec 19 call";
  its result: "mean", "mean gain", "mean result".
- The closure: "spreads as a chain of dealers" (state line), "the nearest" (Spreads), "best
  closure" (Fit's text), "implied" (Fit's column, whose unit changes with it). The word is
  explained only in THEORY.md.
- "Quotes" is a button (Load quotes), a tab (the table) and what Volatility and Price plot.
- "interval" (Law) is "expiry" everywhere else; "business day" there, "days" in Fit.
- `stock cost, bp`, `paths`, "loss" stand unexplained on every tab.

**Colours.** Two colours carry seven meanings; a gain has none of its own.
- Blue and orange are the model's bid and ask (Volatility, Price). They are also: bought at
  the ask and sold at the bid (tooltip, Hedge's histograms: the sale at the bid in the ask's
  colour); paths ending out of and in the money (Hedge's upper plots, in the same legend line);
  early and late intervals, and the ten highest and ten lowest paths (Law); "held to expiry" and
  "a chain of dealers" (Spreads, with a green third); share in band and loss (Fit); below and
  above zero (Network); a gain (Quotes, Picks: orange, for buys and sells alike); the fit's
  state line (orange).
- The market is grey bars in Volatility and Price, grey circles in Spreads. Faint grey is "no
  volatility at this bid" in Volatility and "in the money" in Spreads.

**Units.**
- Strikes are dollars in the tables and tooltips and log(strike / forward) on every plot's axis
  (-0.19 to 0.2), which no trader quotes.
- Volatility is a fraction on the axis (0.27) and a percentage in the tooltip and the Law table.
- Spreads: half spreads as log10 of dollars (axis -2.5 to 1) in Spreads, whole spreads in
  dollars in Fit, the floor in cents in the state line; "days paid for" as log10 in Spreads and
  plain in Quotes and Fit.
- Money is "currency" without a sign; the backtest is in basis points of the forward, the
  picks above it in dollars a share.
- Dates are "Dec 19" on plots and "2025-12-19" in tables.

**Clicks.**
- Plots look alike everywhere (the frame brightens under the pointer), but only Volatility's
  and Price's answer the pointer and the click.
- A click on a plot enlarges an expiry; a click on a Quotes row chooses a contract for another
  tab, with a delay of one report and no sign there; the Picks rows, the contracts one would
  most want to see hedged, cannot be clicked. The Hedge tab does not say how its contracts are
  chosen.
- **Fit** before a chain is loaded does nothing and says nothing; **Load quotes** stops a
  running fit and drops its result without asking; a changed `stock cost` or `paths` waits for
  the next Fit without a sign; **Quit** leaves a trader at a shell prompt.

**Layout.**
- The legend lines of Volatility, Price, Spreads and Hedge are one unwrapped line each of 150
  to 240 characters: cut at the window's edge. Quotes, Network, Picks and Fit wrap theirs.
- The explanation is above the content (Quotes, Network, Picks), below the table (Fit), between
  plots and table (Law), or only in the README (Hedge's default contracts, Spreads' closures).
- Volatility and Spreads share a grid of four columns with different pairs in it: calls and
  puts of an expiry in one, half spread and days of an expiry in the other.
- Axes have no names: three levels on the right, the two ends below, the title inside the frame.

## What I would reconcile

1. **Order by the trader's questions, not by date written**: the chain (Volatility and Price
   as one tab with a switch of unit: one question, one state already), the table, the trades
   (Picks), one trade hedged (Hedge), then why: spreads, the stock's law, the fit; Network
   last, as the developer's view. Each tab's first line says in plain words what it answers.
2. **One selection.** A contract clicked anywhere (a plot's point, a table's row, a pick) is
   the selected contract everywhere: marked in the plots and tables, shown in Hedge.
3. **One vocabulary**, each term defined once where it first appears and used unchanged:
   market bid and ask; model bid and ask; inside the market; cost to hedge; risk left;
   worst 1 in 20; days paid for; sell at bid, buy at ask.
4. **One meaning a colour**: grey the market, blue the model's bid, orange the model's ask,
   and nothing else in those two; a gain and a loss get their own pair; series (closures,
   intervals, paths) a neutral ramp.
5. **Units a trader reads**: strikes in dollars on the axes (the spacing may stay
   logarithmic), volatility in percent, spreads in cents with the logarithmic axis labelled in
   cents, one date format, a currency sign.
6. **Every plot answers the pointer** with the numbers under it, and has named axes.
7. **Explanations in one place** on every tab, wrapped, short; the long ones (closures, the
   network) behind the pointer or in THEORY.md.
8. **The buttons say what they will do**: Fit greyed with its reason before a chain; the
   fit's state in words a trader uses, apart from error messages; changed inputs marked as
   "at the next fit".

What stays: every measured number, the three closures, the Network tab. Decisions on each
point follow the trader's first report: a finding of its own outranks my guess of it.

## Reconciled, round 0 (from the audit alone; `dh-gui.cpp`)

Decisions, each with its reason:

- **Vocabulary**: a comment at the head of the drawing code and a table in the README are the
  one list. "Break-even" (to buy, to sell) replaces "replicating it costs", "manufacturing it
  costs" and "model's value": it is the price at which the hedged trade gains nothing on
  average, which is what a trader compares a quote with. "Inside" replaces "in band" and its
  variants (a trader's "inside the market"). "Risk" is one deviation of a hedged result, "risk
  left" its share of the unhedged; "worst 1 in 20" replaces "worst twentieth" and "worst 1/20".
  "Closure" stays, as THEORY.md's word, explained in the Spreads tab's first lines; the state
  line no longer names it (it flipped between reports). "Period" replaces "interval" (Law,
  Network): the stretch from one expiry to the next.
- **Colours**: blue and orange are the two sides of the market and nothing else: the model's
  bid and a sale at the market's bid; the model's ask and a purchase at the market's ask
  (0.1.8 had the sale in the ask's colour). A gain is green, a failure red. Closures, periods,
  lowest and highest paths and the network's signs take three series colours (violet, teal,
  yellow). Hedge's paths are bright in the money and faint out of it; single lines are white.
- **Units**: strikes in dollars at the ends of every strike axis (the spacing stays
  logarithmic, so expiries line up at the forward); volatility in percent on the axis; the
  Spreads tab plots whole spreads, as the Fit tab's table has them, on a logarithmic axis
  labelled in dollars, with floors in cents of spread; days paid for labelled in days; one date
  (`Dec 11`) and one contract name (`Dec 11 300 call`); a closure's miss as a factor
  (`exp` of dh-fit's number, a spread of log ratios) in place of the bare number.
- **One selection**: `selected` (three at most, as dh-fit hedges three) is changed by a click on
  a contract on any tab (Chain and Spreads plots: the contract nearest the pointer; Table and
  Picks rows), named under the buttons with a button each to drop it, ringed in the plots and
  highlighted in the tables. It is cleared when a chain is loaded: 0.1.8 kept the row numbers of
  the chain before, which then named other contracts. A plot's click no longer enlarges an
  expiry: "expiry: all, Nov 23, ..." above the plots does, for Chain and Spreads alike.
- **One pointer**: a contract's box is one function, the same on Chain and Spreads; every other
  plot shows the pointer's values in its axes' units along its lower edge.
- **Order**: Chain (Volatility and Price as one tab with a switch), Table (was Quotes), Picks,
  Hedge, Spreads, Law, Fit, Network. Each tab begins with a wrapped paragraph in one grey: the
  question it answers, how to read it, what a click does.
- **Buttons**: Enter in `symbol` loads; Fit is greyed until a chain is loaded and says why
  under the pointer; `stock cost`, `paths`, the token and Quit explain themselves under the
  pointer; inputs changed during a fit say "at the next Fit"; the state line reads "Fitting" or
  "Stopped", "still improving", "settled" or "getting worse", and an error is red.
- Not done, and why: Picks' rows show both their trade's colour and the selection's highlight,
  which hides the trade's word on a selected row (cosmetic). The Network tab stays, last, named
  as the developer's view.

The loop used: `build/dh-ui-evidence/native/` builds `dh-gui` for the host against ImGui
1.92.9b (the pin) and tours it on Xvfb `:153` with stand-ins for `curl` and `dh-fit`
(`tour.sh click:X:Y shot:NAME ...`), 10 s a round, no GPU. Its click tool lost a release when it
exited before the X server had taken it (`XSync` and a close fixed it): not a fault of `dh-gui`.

## Trader round 1 (0.1.8 as published; `work/dh-trader/reports/round-1.md`, its pictures in `shots/`)

Each finding, how it was reproduced, and what was done.

| # | The trader's finding | Reproduced | Done |
|---|---|---|---|
| 1 | The Hedge plot of a put sold is a flat line at zero (`shots/043.png`) | The plot's axis was 0 to 1 and `Plot::at` clamps: `dh-fit` holds short stock against a put sold (`policy` takes the contract's sign), so every point lay on the lower edge | The axis is -1 to 0 where the holdings are below zero. The title has the holding now and the Black delta at the market's middle, the trader's yardstick ("I expect about -0.25 to -0.3") |
| 2 | A selection shows only while the fit runs, and Fit again threw the fit away | Stop killed `dh-fit`; Fit starts from a normal law (THEORY, decision on where a fit starts) | **Pause** in place of Stop: `dh-gui` writes `/tmp/dh/chain.txt.hold`, and `dh-fit` then waits after its next report, answering a changed selection from that report's batch (`DH shown`, its residuals and hedges, `DH end`). **Resume** removes the file. **Start over** is the old Stop and Fit, named for what it does |
| 3 | Picks and gains change at every report; nothing says the fit is done | The fit has no last iteration (the README said so; the GUI did not). One report's average over 20 x 1,024 paths of a result that deviates by 1.95 has a standard error of 0.014: the trader's +0.023 to +0.036 | The state line says the fit has no last iteration and that Pause holds the numbers; "Settled" once the loss is level. Picks has each gain's **noise** (the risk over the root of the report's paths), **gain / noise**, and in how many of the last ten reports the contract was a pick. Hedge's averages, of one batch, carry their noise too (0.061 for that put: the +0.023 to +0.104 the trader saw) |
| 4 | Two thirds inside, a model spread a quarter of the market's, a model bid under zero | The first two are the model's numbers, shown as they are (integrator: leave them to the model). The bid: `model_bid` is a break-even less a charge, under zero where the charge is larger | A model bid of zero or less reads `none` in the table and the box, and the Chain tab says where the bid line stops. The box now splits a model quote into its break-even and the charge a side, which the trader missed ("nothing shows that split") |
| 5 | "The picks did not hold up" stands under the picks | Seen in `shots/042.png` | It is the Picks tab's first sentence now: "What the model would trade, not advice: on AAPL's history such picks did not hold up (the table below)" |
| 6 | A click on a pick does nothing; 208 rows cannot be sorted | Picks' rows were plain text; the table had no sorting | Round 0's shared selection (a pick's row selects). The Table sorts by any column on a click of its header and shows all expiries or one |
| 7 | No greeks, stock price, strike axis, size or multiplier, exit before expiry | - | See "What belongs here" below |
| 8 | Words: "deviations" three ways, "days paid for", "risk left", "the floor", "law", "chain of dealers" | - | "Deviation" is gone as a bare word: "risk" (dollars), "standard deviation of the stock's move to expiry" (near the money), a closure's number by its name ("price of a day's risk", "price of the risk", "days to get out"). "Risk left" says what over 100% means. The floor is "a part of the spread every contract pays whatever its risk, as a tick is". The Law tab is **Stock**, and its table's column "volatility, a year" is named as the model's term structure. The three closures are each said in a clause on the Spreads tab |
| 9 | A two-day-old close shown as the chain; the token box suggests an account | The status read "quotes of 2026-11-19 21:00 UTC" two days later | The chain's line: symbol, the stock's price, the quotes' weekday and time, their age, and without a token "(the service gives the last session's close, not live quotes)". The token's field shows "none needed for AAPL" while empty |
| 10 | SPY fails with a cut-off raw error and AAPL's screen stays up under SPY | Native build with a stand-in `curl` that answers as the service did: the same line | The message is the service's own words in a sentence, red, wrapped: `SPY: the service gave no chain: "Invalid token header. No credentials provided." Without a token it gives AAPL alone. Still showing AAPL.` The chain's line keeps naming what is shown |

Also from the report's body: nothing moved for the first eight seconds of a fit ("Fitting: the
first prices come with the first report, after 20 iterations" now); the Price tab "shows nothing I
can use" (prices on a logarithmic axis now, where a far option's cent shows as a near one's
dollar does); the Network tab "sits between the two tabs I need" (last, since round 0); how the
26 contracts an expiry were chosen and how early exercise and dividends are treated (the Table
tab's first paragraph says both).

### What belongs here (finding 7 and the wishes), and why

- **In**: the stock's price (the chain's line); strikes in dollars on every axis, with the
  forward's value named; the Black delta beside the model's holding (Hedge's title, the
  contract's box): the one greek the model has a counterpart of; "a listed contract is 100
  shares" where results are per share.
- **Not in the GUI, the model's to answer**: gamma, vega and theta (the model has no volatility
  to differentiate by: THEORY, decision 4; a Black vega beside its numbers would be another
  model's); an exit before expiry at the market (the model prices a trade held and hedged to
  expiry; `dh-37` is that question); commission and borrow (inputs of the model's costs, of
  which the stock's is typed); early exercise and dividends (`dh-12`, `dh-16`); the straddle
  hedged with other contracts (measured in the backtest, `dh-39`, not a thing `dh-fit` computes
  on a loaded chain); live quotes (`dh-20`, a token).
- **Not in**: positions, multi-leg tickets, an own price, copying out: it shows a model, it is
  not a trading screen. A sortable "edge in vol points" column: the Picks tab is that list, in
  dollars and basis points, with its noise.

### After my own session on the round-1 build (2026-11-21 14:52, `shots/045.png` to `051.png`)

- A call's hedge plot took the put's axis when one holding dipped under zero, and its
  holdings above zero were clamped out of sight: the axis is the contract's own now (zero to one
  for a call, minus one to zero for a put), widened by quarters where a holding is outside it.
- A failed load ended the running fit before it knew the chain would not come: the fit now ends
  only when another chain is there.
- Measured: an image build of `deep-hedger` after a change of `dh-gui.cpp` or `dh-fit.mojo` takes
  65 to 95 s (the first in a tree 7 min, 290 s of it preparing sources); the browser test 8 to 14 min
  for both browsers. `scripts/package-pages.sh` packages the whole catalog (21 of 268 images
  accepted in 7 min), so the trader's copy is `cp -al` of the tree instead: measured, the copy's
  snapshot kept its digest through the next image build here.
- `work/round1113` went away during the afternoon, and with it the `node_modules` this tree's
  link pointed to through `work/integrate-018`: the link now points at the root checkout's.

## Trader round 2 (the round-1 build; `work/dh-trader/reports/round-2.md`)

All five tasks in 20 minutes without getting stuck; it would still not trade on it. Each of its
ten, how it was reproduced or measured, and what was done.

**The measurement.** `build/dh-ui-evidence/capture.mjs` ran the served build in Chrome on the
GPU: AAPL's chain of 2026-11-19 (208 contracts), 1,000 iterations of 1,024 paths, the three first
picks selected after a minute; then, from the Dolly shell, `curl` posted `/tmp/dh/chain.txt` and
the fit's whole output (12.8 MB, 50 reports) through the HTTP broker to a server of the script's.
`build/dh-ui-evidence/analyse.py` counts it (`analyse-1.log`). Means over the last ten reports:

| contracts | n | both break-evens inside | bids and asks inside | model bid under market bid | model ask over market ask | market spread, $ | model spread, $ | median model / market | risk left |
|---|---|---|---|---|---|---|---|---|---|
| out of the money, within 1.5 deviations | 78 | 97% | 45% | 57% | 54% | 0.426 | 0.426 | 1.01 | 35% |
| out of the money, beyond | 36 | 82% | 40% | 83% | 34% | 0.262 | 0.244 | 1.00 | 45% |
| in the money | 93 | 99% | 95% | 7% | 2% | 2.488 | 0.339 | 0.11 | 11% |
| all | 208 | 95% | 66% | 39% | 27% | 1.319 | 0.355 | 0.63 | 27% |

The middle of the two break-evens sits at 0.50 of the market's band (quartiles 0.38 to 0.62) out
of the money within 1.5 deviations, at 0.27 (0.10 to 0.45) beyond, at 0.45 in the money.

| # | Finding | Measured | Done |
|---|---|---|---|
| 1 | Two averages for one trade: +0.043 on Picks and Table, -0.022 on Hedge, noise 0.014 and 0.065 | Both were true and of different things: Picks and Table show the report's mean over its 20 iterations' batches, Hedge showed the mean of the last batch alone; 0.065 / 0.014 is the root of 20 | One computation: Hedge's averages, their noise and its upright lines are the report's; its histogram is said to be the last batch |
| 2 | "66% inside, 50% for January, and more fitting does not help" | The 66% counted bids and asks, which carry the closure's charge. Of the break-evens, the quotes less their charge, 95% are inside. Out of the money the model's spread is as wide as the market's (the closure's number is set so), and two quotes of one width are both inside only where they coincide: 45% there is about what a perfect match scores | The state line, the Fit tab's plot and a column of its table are of the break-evens; "bid, ask in" stays beside it, and `[more]` says why half is its ceiling out of the money |
| 3 | "The model's spread is a third of the market's" | Out of the money 0.368 against 0.374; in the money 0.339 against 2.488: the mean over all contracts was the in-the-money closing quotes | The Fit tab's spreads are out of the money and in it apart, and `[more]` says the out-of-the-money agreement is by construction. "Off by a factor of 1.57" stays: it is how well one number an expiry gives the shape |
| 4 | Picks are sales of far wings, where the fit is worst | Beyond 1.5 deviations the break-evens sit a quarter of the way up the market's band: the model prices far options under the market, as the backtest's README said. The model's, and the backtest's verdict stands above the list | "Near the money" stays a column; nothing hidden |
| 5 | No spreads, size, own price, exit, commission | - | The commission's arithmetic is said (65 cents a contract is 0.0065 a share: the size of the smallest picks' gains). The rest is left out: see round 1's "What belongs here" |
| 6 | One greek, no hedge by day | - | The hedge's answer to a move: `dh-fit` reports what the hedger would hold today were the stock 1% lower or higher (`DH move`), and the Hedge tab shows it beside Black's deltas at those prices: the model's own counterpart of gamma. The pointer on a hedge plot shows its day and holding in a box (the trader had not seen the line at the plot's foot). Vega and theta: no (round 1) |
| 7 | A sold far call starts short (-0.01 against Black +0.03) | Over 25 reports the three far calls' starting holdings have means +0.004, 0.000, 0.000 and a deviation of 0.007 from report to report (range -0.014 to +0.020); Black's are +0.015 to +0.034. The sign is the hedger's jitter between reports around zero; that it holds nothing where Black holds two or three hundredths is the model's | Nothing in the GUI: the number is shown as it is |
| 8 | The pick list still changes, also after pausing | Of 28 picks that came or went between two reports of the fit's second half, 26 had a gain under twice its noise; 6 of the last 8 were picks in each of the last ten reports. After Pause one more report arrives, as the fit stops at its next | A pick within twice its noise is faint. The state line reads "Pausing at the next report" until `dh-fit` says it holds (`DH held`), then "Paused" |
| 9 | A 33-hour-old close, AAPL only | - | A token's matter (`dh-20`) |
| 10 | Wording and length | - | Each tab starts with one or two lines; the definitions are under the pointer on `[more]`. A closure's number is said as what it is ("charge: 0.017 of a day's risk", "out after 3 days"). Days under a hundredth read "< 0.01". "In bp of stock". Start over stands apart from Pause. The symbol's field returns to what is shown after a failed load. The lines of a two-day hedge fill their plot |

**Corrected on 2026-11-21, 16:00.** The round-3 build's Fit tab and state line say the
break-evens are "what the fit works on". That is wrong: `quote` in `dh-fit.mojo` takes the loss
of the model's bid and ask with the closure's charge on (THEORY.md, "Calibration"); 0.1.8's
GUI text ("the two middles' distance outside the bands") had it wrong before me and I carried it
on. The tree after `frozen-3` says it as it is: the state line and the Fit tab give the share of
bids and asks inside and how far the others lie outside, in market spreads, and the break-evens'
share is a column and the faint line beside them.
