# Deep hedger: one GUI a trader finds their way through

- STATUS: OPEN
- PRIORITY: 140
- TAGS: dh,demo,0.1.9

The owner, 2026-11-21: "keep working on improving the deep hedger. Might be time to reconcile
the GUI a bit now. Use a separate 'trader agent' with no programming knowledge as a test user."
The brief: `work/briefs-2026-11-21/deep-hedger-ui.md`. Branch `feature/dh-ui`, from main
`2afb415aa`. The model and its numbers are not this task's subject.

## State (2026-11-21, phase 1)

Done: the test user's harness and this audit of the GUI as 0.1.8 published it. Left: the
trader's first report, then the reconciliation in `dh-gui.cpp`, a round at a time (phase 2).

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
