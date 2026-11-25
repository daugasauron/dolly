# Round 1: a trader's first session with the deep hedger

One sitting, about 35 minutes at the screen after the page came up (the page itself took some
minutes to open, as warned). AAPL only. I had no marketdata.app token.

Short answer: I could get the chain, the tool's bids and asks, a list of "picks" and a risk picture
for one trade. I could not find out how it would hedge the trade I chose: the hedge plot for my put
was an empty flat line. I would not put money on its prices. The tool itself says, on the Picks
tab, that its picks "did not hold up" on history, and that is the most useful sentence on it.

## The five tasks

### 1. Show AAPL's options and the tool's own prices: managed, about 6 minutes

- The page opens with "Load quotes to begin." and an empty box labelled "marketdata.app token"
  (`shots/017.png`). I had no token and expected to be stuck. Pressing "Load quotes" with the box
  empty worked for AAPL. Nothing says the token is optional for AAPL.
- What loaded is "quotes of 2026-11-19 21:00 UTC, 208 contracts, 8 expiries" (`shots/018.png`).
  Today is the 21st, so this is Thursday's close, two days old. It is never called stale or
  "sample"; a trader would take the first screen for live. I never saw the stock price itself,
  only a "forward" per expiry on the Fit tab.
- 26 contracts per expiry, strikes roughly 320 to 382.5 for the near ones. I do not know how the
  26 were chosen or what was left out. No volume, open interest or size anywhere.
- After loading there are market bars but no model. I had to guess that "Fit" produces the model
  prices. After pressing it the Volatility tab looked identical for a while (`shots/019.png`);
  the only sign of life was the button turning to "Stop" and an "iteration N, 2.x a second" line.
  The model lines appeared on the plots only later (`shots/029.png`, iteration 520). There is no
  "done": the line says "level", "falling", "rising" in turn, and it kept running until I stopped
  it. I did not know when the prices were fit to look at.
- The table I actually wanted is the Quotes tab (`shots/024.png`): market bid, market ask, model
  bid, model ask per contract. That is the fifth tab; I would have expected it first.

### 2. Find what is cheap or dear, choose a trade: managed, about 8 minutes

- The Picks tab (`shots/021.png`, `shots/031.png`, `shots/042.png`) lists them: "sell at bid" or
  "buy at ask", "at", "model's value", "mean gain", "deviation", "within 1.5 deviations".
- The list changed every time I looked while the fit ran: 11 picks, then 8, then 7, then 5. Two
  "buy at ask" picks in the first picture were gone in the next. Which list is the answer?
- Almost everything is "sell at bid" on far wings worth 3 to 30 cents (Jan 430 call at 0.07,
  Nov 23 370 call at 0.03) for a "mean gain" of half a cent to three cents. On a 1 to 5 cent
  option that is inside the tick. That is selling lottery tickets, not an edge.
- I chose the one pick the tool marks "yes" under "within 1.5 deviations" and which stayed on the
  list throughout: sell the Nov 23 342.5 put at the 1.53 bid (market 1.53 / 1.80, model about
  1.44 / 1.55, model's value 1.49 to 1.51, mean gain +0.023 to +0.036, deviation about 1.95).
- That is two cents of expected gain against a deviation of nearly two dollars, on a 27-cent-wide
  market, with two days to expiry over a weekend. As a trader I would not do it; I chose it only
  because it was the tool's best-supported pick.
- "mean gain" is in dollars per share, I assume; no contract multiplier, no size, no commission.
- I expected a per-contract "edge to mid" or an edge in vol points, sortable. The Quotes table
  cannot be sorted or filtered, and it is 208 rows.

### 3. How would it hedge the trade, and what does it risk: half managed, about 12 minutes

- Clicking the pick's row on the Picks tab does nothing (`shots/032.png`). The way in is to find
  the same contract by eye in the 208-row Quotes table and click it there (`shots/034.png`).
- The Hedge tab then still showed three Dec 11 calls I had never asked for (`shots/035.png`).
  The Quotes tab does say "the Hedge tab shows that contract from the fit's next report", but I
  had stopped the fit so that the numbers would hold still. So nothing happened.
- I pressed "Fit" again. It threw the fit away and started from iteration 0: "50% of the model's
  bids and asks in the market's bands, loss 2.1" (`shots/036.png`). I waited about four more
  minutes to get back to where I was.
- When it came back, the top plot, "the stock held by day", for "short the Nov 23 put at 342.5,
  forward 349.46" is one flat blue line on the bottom edge, from 0 to 1 on an axis that goes to 2
  (`shots/038.png`, `shots/043.png`). The scale is 0 to 1. A short put is hedged with short
  stock, so I expect about -0.25 to -0.3 here; either the plot cannot show a negative holding or
  the tool does not hedge this put at all. I cannot tell which. The same plot for the calls
  (`shots/025.png`) did show holdings between 0 and 1 moving day by day, so I believe it works
  for calls.
- So for my trade I never learned the hedge: no starting delta, no number of shares, no table of
  holdings by day, nothing under the pointer on that tab (`shots/039.png`, `shots/040.png`).
- The risk part I did get, from the histogram below: "sold at 1.53: mean +0.093, worst twentieth
  -5.42" and "bought at 1.80: mean -0.379, worst twentieth -3.36". I read "worst twentieth" as the
  average of the worst 5% of outcomes, in dollars per share. So: make 2 to 10 cents on average,
  lose about 5.40 in the bad 5%. That is a clear and honest picture, and it says don't.
- The mean for the same trade read +0.104, +0.046, +0.023, +0.093, +0.088 on successive looks
  (`shots/036.png`, `038`, `039`, `043`, `044`). The noise between reports is larger than the
  edge being reported.
- No greeks anywhere: no delta, gamma, vega or theta for a contract or for the trade.

### 4. Would I trust the prices: managed to judge, about 6 minutes; answer no, not yet

- The headline is on every tab: "66% of the model's bids and asks in the market's bands". So a
  third of the model's quotes fall outside the market's bid-ask. By expiry on the Fit tab
  (`shots/028.png`): 71% and 75% for the nearest, 52% for Dec 31, 56% for Jan 15. It is worst
  where I would have the most time to be wrong.
- It never got better: the share-in-band curve is flat at about 0.65 from iteration 40 to 480,
  and the "loss" bounces (0.23, 0.39, 0.33, 0.29) with no trend.
- The model's spread is far tighter than the market's: "market spread 1.319, model spread 0.357"
  overall; Nov 23 is 1.175 against 0.078. In the money the model quotes 3 to 15 cents wide where
  the market is 2 to 3 dollars wide (Nov 23 320 call: market 28.30 / 30.65, model 29.553 /
  29.621). If bid and ask are "what hedging each side costs", it is telling me deep calls cost
  nothing to hedge and the market's width is all rent. I do not believe that as it stands;
  those quotes at the close are wide because nobody is there.
- A model bid below zero: Dec 31 415 call, model bid -0.033, model ask 0.120 (`shots/041.png`).
- On the Volatility plots (`shots/029.png`, `shots/030.png`) the model's two lines track the body
  of the skew reasonably and miss the wings: the model ask line turns up or down sharply at the
  last strikes (puts Nov 25, puts Dec 11), and the far calls sit outside.
- The pointer on a strike gives a good box (`shots/030.png`): "market 0.200 to 0.320, 20.3% to
  22.1%; model 0.184 to 0.319, 20.0% to 22.1%". But the next line says "replicating it costs 0.254
  short, 0.249 long", which is a half-cent spread, while the model quote is 13.5 cents wide. The
  rest is presumably the "charge for the risk", but nothing shows that split.
- The tool's own history table (Picks tab, lower half) is what settles it: in the period "scored
  once", 2023-01 to 2025-11, "best deal among contracts within 1.5 deviations of the forward, bp a
  trade: -1.84, -2.05", "its worst trade: -31, -75", and "What it says: the picks did not hold up
  ... The model's stock hedge is no better than a Black-Scholes delta." I respect that it says
  so. It also means the Picks list above it is a list I am told not to trade.
- The one claim in its favour: "Hedging a straddle with other contracts as the model chooses them
  left less risk than the Black-Scholes hedges in both periods" (41 to 100 against 149 to 204).
  That interests me more than the picks. I found no way to see or try that hedge on the screen.

### 5. Anything else

- Another symbol: I typed SPY and pressed "Load quotes". The answer was a line running off the
  right edge: `Not a chain: {"s":"error","errmsg":"Invalid token header. No credentials` and the
  screen kept showing AAPL's fit and my AAPL put under a box that said SPY (`shots/044.png`).
- "0.25 stock cost, bp" and "1024 paths" I left alone. I take the first as the cost of trading
  stock in the hedge, a quarter of a basis point, which is cheap for anyone but a market maker.
  No option commission, no borrow, no rate or dividend input is visible (a "discount" column on
  the Fit tab shows what it backed out).
- Early exercise and dividends are never mentioned. These are American options on a dividend
  payer; deep in-the-money puts are quoted and fitted as if nothing were special about them.
- No position, no multi-leg trade, no spread or straddle ticket, no way to enter my own price.
  Everything is one contract, at the market's bid or ask, held to expiry. I never hold to expiry.
- Nothing can be copied out or saved that I could see.
- The Network tab (`shots/027.png`) is grids of coloured squares titled "hedger: first moment",
  "root of second moment", "Adam's mean of its gradient". It is of no use to me and it sits
  between the two tabs I need.

## Words, numbers and colours I could not read, and my guess

- "deviation(s)", used for at least three things: the header of each Spreads plot ("half spread,
  Nov 23: 0.018 deviations"), the Picks column "deviation" (1.958, in dollars?), and "within 1.5
  deviations of the forward" (a distance in strike). Guess: standard deviation each time, of
  different things. The "implied ... 0.023 deviations" column on the Fit tab I could not guess.
- "risk left" (45% for my put, 7% deep in the money, 122% for a far call): guess, the share of
  the option's own swings that the stock hedge does not remove. Over 100% I cannot explain.
- "days paid for" (0.00, 0.01, 3.89, "> expiry"): the text says "the days of that risk a market
  spread pays for at one deviation, over the floor". Guess: how many days of leftover hedging
  risk the market's spread compensates. I do not know what "the floor" is.
- "in band": "both", "bid", "ask" or blank. Guess: which of the model's two quotes lies inside
  the market's bid-ask. Blank means neither.
- "hedge cost" (0.013 for my put): guess, expected stock trading cost of the hedge, in dollars.
- "spreads as held to expiry, over 0.0 cents" alternating with "spreads as a chain of dealers"
  and "spreads as out after some days, over 8.0 cents" in the status line: three ways of
  explaining the spread that the tool switches among by itself. I could not say which was in
  force for the numbers I was reading, nor what "over 0.5 cents" is over.
- "the fitted law", "the Law tab", "kernel", "shock", "the scale's logarithm keeps 0.90 of itself
  a day": guess, "law" is the tool's distribution of the stock's moves, with volatility that
  clusters. The Law table's "the same, a year" column (32.6%, 28.5%, 26.5% ...) I take as the
  annualised vol per interval, the nearest thing to a term structure on the tool, and I only
  found it by accident.
- "generator's loss", "log10 of the generator's loss": a fitting score; lower is better. No idea
  what value is good.
- Spreads tab (`shots/023.png`): small circles, faint circles, a blue line, a green line, an
  orange legend entry with no orange line that I could see, "off by 0.52", "off by 1.16", axes
  in log10. I got nothing from this tab.
- Colours: orange is "model ask" on Volatility and Price, "sold at the bid" on Hedge, "paths that
  end in the money" on the same Hedge tab, "late" on Law, and a positive gain in the tables. Blue
  is "model bid", "bought at the ask", "out of the money", "early". On the Hedge tab one sentence
  gives each colour two meanings ("above: paths that end in the money; below: sold at the
  market's bid"). I had to reread it every time.
- Volatility tab: white bars are "market bid to ask" in vol; the tall grey bars on one side of
  each plot are, I guess, in-the-money contracts drawn faint. The x axis is "log(strike /
  forward)", -0.21 to 0.201, not strike; I had to hover to learn which strike a bar was.
- Price tab (`shots/022.png`): the model's bid and ask and the market lie on top of each other at
  that scale. It shows nothing I can use.
- "GPU: nvidia blackwell · no shader-f16" in the corner of the first screen: not for me.

## What I would need before putting money on it

1. Live quotes with a time stamp I can trust and the stock price on the screen, and an honest
   label when the data is a stored close.
2. A fit that finishes, says it has finished, and gives the same picks twice in a row.
3. The hedge for the contract I pick, in numbers: shares now, shares by day, for puts as well as
   calls, and the greeks beside the model's.
4. Edge stated against my real costs: commission, the multiplier, exit before expiry at the
   market, not only "held to expiry".
5. An explanation of why the model's spread is a quarter of the market's, and no negative bids.
6. Treatment of early exercise and dividends stated, and the deep in-the-money contracts either
   handled or left out.
7. A history table that comes out the other way. Today it says the picks lose out of sample; I
   believe it.
8. The straddle hedged with other contracts, which is the one result that held, made into
   something I can look at and try.

## The ten things that most got in my way, worst first

1. The hedge plot for my chosen put was an empty flat line at zero: I never saw how the tool would hedge it (`shots/043.png`).
2. To show a chosen contract on the Hedge tab the fit must be running, and pressing Fit again threw away the fit and started over (`shots/036.png`).
3. The picks and their gains change at every report while fitting (11, 8, 7, 5 picks; mean +0.023 to +0.104 for one trade), and nothing ever says the fit is done.
4. Only two thirds of the model's quotes are inside the market, the model's spread is a quarter of the market's, and one model bid is negative (`shots/028.png`, `shots/041.png`).
5. The tool's own history says "the picks did not hold up", directly under the list of picks it offers (`shots/042.png`).
6. Clicking a pick does nothing; the contract has to be found again by eye among 208 unsortable rows on another tab (`shots/032.png`).
7. No greeks, no stock price, no strike axis, no size or multiplier, no exit before expiry: none of the things I trade by.
8. The words: "deviations" for three different things, "days paid for", "risk left", "the floor", "law", "chain of dealers", with explanations I had to read three times.
9. The quotes are a two-day-old close presented as the chain, and the token box suggests I need an account when AAPL loads without one (`shots/017.png`, `shots/018.png`).
10. Another symbol fails with a cut-off raw error and leaves AAPL's screen up under the name SPY (`shots/044.png`).
