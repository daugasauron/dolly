# Round 4: a trader's fourth session with the deep hedger

One sitting, about 15 minutes at the screen, at http://127.0.0.1:9060/deep-hedger/. AAPL only, no
marketdata.app token. Nobody told me what had changed; what follows is what the screen showed. I
did not try a second symbol this time, and I did not open every "more" on the Internals' Network
page beyond its first line.

Short answer: the five tasks take ten minutes now, half of it waiting for the fit. A colleague
could use the screen without me. And the screen is now honest, in places more severe about the
model than I was in round 3. I would still not put money on it; nothing on the screen asks me to.

## The five tasks, quickly

### 1. AAPL's options and the tool's prices: managed, about 5 minutes, nearly all waiting

- "Load quotes", then "AAPL at $349.17, quotes of Thu Nov 19 21:00 UTC, 35 hours old (without a
  token the service gives the last session's close, not live quotes). 208 contracts of 8 expiries
  are kept." (`shots/093.png`). Before the fit, pointing at a strike already gives the market's
  bid, ask and volatility.
- "Fit", and the status line now carries both measures: "inside the market's bid and ask: 66% of
  the model's bids and asks (the others out by 0.39 of a spread), 89% of its break-evens. Just
  started: these are not fitted prices yet." (`shots/094.png`). At iteration 600: "67% ... (the
  others out by 0.27 of a spread), 96% of its break-evens. Settled: no longer improving; the
  numbers still move with each" and there the line runs off the right edge (`shots/100.png`).
- Seven tabs now: Chain, Table, Picks, Hedge, Stock, Fit, Internals. Spreads and Network have
  moved under Internals.

### 2. Cheap or dear, and a trade: managed, about 2 minutes

- Picks (`shots/101.png`). This fit's bright rows: sell the Jan 15 430 call at 0.07 (+0.035),
  the Jan 15 410 call at 0.30 (+0.034), the Dec 18 400 call at 0.10 (+0.013), the Nov 23 370 call
  at 0.03 (+0.006).
- My put from rounds 2 and 3, sell the Nov 23 342.5 put at 1.53, is now a faint row: "break-even
  1.510, average gain +0.020, noise 0.014, gain / noise 1.5, reports 10 of 10". Last round, same
  quotes, same settings, a fresh fit: break-even 1.482, +0.048, gain / noise 3.5. The quotes have
  not changed since Thursday; the fit has. So "10 of 10 reports" is steadiness inside one fit,
  and the edge moves by more than its stated noise from one fit to the next.
- I kept the put as my trade, to follow it through. As a trade it is now nothing: two cents,
  inside its own noise.

### 3. The hedge and the risk: managed, about 2 minutes

- Paused, clicked the row, opened Hedge (`shots/102.png`): "Nov 23 342.5 put sold: stock held,
  now -0.33 (Black delta -0.25)"; "were the stock 1% lower today: -0.43 (Black -0.37); 1% higher:
  -0.20 (Black -0.16); risk left 46%".
- "sell at bid 1.53: average +0.020 (noise 0.014), worst 1 in 20 -4.71"; "buy at ask 1.80:
  average -0.306 (noise 0.014), worst 1 in 20 -3.44".
- Table and the Chain hover give the same: +0.020, -4.710; -0.306, -3.440; model 1.447 / 1.557;
  break-even to sell 1.510; risk left 46%; hedge cost 0.013 (`shots/103.png`, `shots/104.png`).
  The tabs agree, as in round 3.
- Last round's unexplained call is now explained under "more": "Far from the money the model
  holds next to nothing where Black holds a few hundredths: it leaves those options unhedged, and
  their risk left is high."

### 4. Trust in the prices: judged in about 3 minutes; no, and the screen now says why

- Fit tab (`shots/100.png`). Per expiry "inside" 73%, 73%, 75%, 69%, 69%, 69%, 48%, 56%; "outside
  by" 0.21 to 0.39 of a spread; "break-evens in" 85% to 100%; all: 67%, 0.27, 96%.
- The text under "more" told me something I had wrong in round 3. I had praised the model's
  out-of-the-money spread for matching the market's (0.374 against 0.368). The screen: "The
  charge is not fitted to prices: at each report it is set from the market's own spreads, one
  number an expiry, so that half the expiry's out-of-the-money contracts have a wider model
  spread than market spread. So out of the money the two spreads agree in size, though not strike
  by strike". The match is arranged, not found. It goes on: "half inside, the others a little
  outside on either side, is as good as it gets there." So 67% is near the ceiling of what this
  model can do, by its own account.
- In the money: "the model's spread is about what it is out of the money, and a market's is
  often far wider, most of all at a close." 2.488 against 0.343. Stated, not explained away.
- The forward: the column is now "paths' mean" with "it is off the forward by the batch's
  sampling noise (a dollar or so at 40 days), not by a drift of the model's." That answers my
  round 3 worry about a drifting forward. It also tells me a batch of 1024 paths is a dollar
  uncertain on the stock at 40 days, which is a lot beside picks of one to four cents.
- The loss: "it has no good value of its own, and it rises and falls from report to report with
  the paths drawn." That was my question; the plot still saws between 0.18 and 0.67.
- The history table and verdict stand unchanged under Picks.

### 5. Anything else

- The Table has lost "days paid for"; I do not miss it. It keeps what is left out: "options are
  priced as exercised at expiry only ... no dividend is assumed before expiry."
- Still one contract at a time, at the market's bid or ask, held to expiry; commission named,
  not taken off; no vega or theta; the straddle hedged with other options still only a table row.

## Handing it to a colleague: every tab and every "more"

"more" is now a button; a click opens the text above the plots and turns it to "less", the
plots move down to make room, and it stays open when I come back to the tab. No covering, no
guessing. What a colleague would misread, find unclear or not find, tab by tab:

- **Top lines.** Clear. He will not know what "0.25 stock cost, bp" and "1024 paths" do or
  whether to touch them; nothing says. The settled status line is cut at the right edge. "Fit" is
  both a button and a tab.
- **Chain** (`shots/095.png`). The tall faint bars will be read as huge volatilities until he
  opens "more": "A faint bar: the market's bid is under the option's value at expiry and has no
  volatility." That sentence is needed without the click. The model's lines running through the
  faint bars and the bid line stopping are explained in the same place.
- **Table** (`shots/103.png`). Two headers are cut: "its worst 1 in..." twice. "risk left" over
  100% is explained only under "more". He will sort by "sell at bid", see green, and take it for
  the list of trades; Picks is where the warning is.
- **Picks** (`shots/101.png`). The best-worded page. He may still misread "reports 10 of 10" as
  confidence; it is not, as my put shows. In the history table: "its worst trade -31, -75" has no
  unit on the row (bp, from the caption); "the same less 65 cents a contract" and "the same
  entered a day late" need the row above to parse; "(rules chosen here)" and "(scored once)" are
  a statistician's words. The sentence beneath says it in plain language and is what he will
  read.
- **Hedge** (`shots/102.png`). With nothing selected it shows "three calls of the middle expiry",
  which he may take for a recommendation. The histogram is "the report's last batch" while the
  averages printed on it are over twenty batches, so the bars' centre and the upright lines need
  not match the numbers; it is said, in small type. The pale overlap colour of the two histograms
  is nowhere named.
- **Stock** (`shots/099.png`). "shock", "scale", "its logarithm keeps 0.90 of itself a day", "a
  shock of two units down moves the next day's scale by +66%" are a modeller's words. The useful
  thing, "volatility, a year" by period as the model's term structure, is in the table at the
  bottom and he should be pointed to it. The last header is cut: "size with the day before's".
  "excess kurtosis 0.4" for the first period against 3 to 6 after is unexplained.
- **Fit** (`shots/100.png`). The table is clear with "more" open and not without it: "outside
  by", "paths' mean", "spread, OTM / model's / spread, ITM / model's" need the paragraph. The
  paragraph is eight dense lines; it is worth reading and he will need to be told so.
- **Internals** (`shots/096.png`, `shots/097.png`, `shots/098.png`). Rightly named and rightly
  last. Network opens with "For whoever works on the model; not needed to read its prices." Good.
  Spreads opens with "How the model's charge for risk is set, from the market's spreads" and has
  no such notice, yet it is the page behind the Fit tab's key admission. "closure", "floor", "off
  by a factor of 1.67 (the nearest)" are defined under "more" now; "days paid for" plots remain
  dots on a scale from 0.0001 to 100 that I still cannot use. The three factors moved from 1.67 /
  1.67 / 3.20 to 1.69 / 1.68 / 2.72 in twenty iterations.
- **Not to be found anywhere:** the rate behind the discount; vega and theta; any way to price a
  spread or straddle, set a size or exit early; any other symbol without a token; a way to save
  or copy; what "Start over" keeps and what it loses; "GPU: nvidia blackwell · no shader-f16" on
  the opening screen.

## Is the screen honest about what the model can and cannot tell me?

Yes. On the three things asked:

- **The headline.** Round 3 led with the easy 96%. Now the hard number comes first: "67% of the
  model's bids and asks (the others out by 0.27 of a spread), 96% of its break-evens". The Fit
  plot draws the bid-and-ask share bright and the break-evens faint. And the text calls
  break-evens "an easier test". Nothing dressed up.
- **The Picks tab's first words.** "Where the model disagrees with the market: not an edge, and
  not advice. Each row is an out-of-the-money contract ... these are the contracts the fit
  misses. On AAPL's history, trading them lost (the table below)." And under "more": "The market
  may be dear there or the model wrong, and the screen cannot tell which; the history says the
  model." That is my round 3 objection, on the screen, in better words.
- **The fit's figures.** It says the spread match out of the money is by construction, that half
  inside "is as good as it gets", that in-the-money spreads are not matched, that the loss "has
  no good value of its own", and that the forward's wobble is sampling noise.

What still looks a little better than it is:

- Green for "average gain" and blue links for "sell at bid" on a page that says these are
  misses. The colours still say "opportunity".
- "noise 0.014" and "gain / noise" count only the paths' sampling. My put went from +0.048 to
  +0.020 between two fits of the same quotes; that is twice the stated noise and is not in it.
  Nothing says a second fit will give a different list.
- "reports 10 of 10" reads as confirmation and is ten looks at the same fit.
- "Settled" reads as "finished and stable". It means "stopped improving".
- "risk left 19%" as the Fit tab's overall figure sits beside the history's "the model's stock
  hedge is no better than a Black-Scholes delta"; the Black figure is not shown alongside here.
- The headline 67% is over all contracts. For the two furthest expiries it is 48% and 56%, and
  the picks come mostly from those and from the far wings.

None of these is concealment; each is one click or one comparison away.

## Words, numbers and colours I could not read, and my guess

- "the others out by 0.27 of a spread": guess, the average distance by which the outside quotes
  miss, in units of that contract's market spread.
- "excess kurtosis", "skewness", "size with the day before's" on Stock: the last I take as how
  much one day's move size carries to the next. No guess why the first period differs.
- "(the nearest)" on Spreads: the rule whose spreads lie closest to the market's and so sets the
  charge. Two rules tie at 1.67 and 1.68; which is used can flip between reports.
- "keep, swing, lean" on Network: not for me, and it says so.
- Colours unchanged and readable: blue the model's bid and "sell at bid", orange the model's ask
  and "buy at ask", green a gain, faint rows weak. Stock and Internals use purple, teal and
  yellow.

## Better and worse since round 3

Better:

- The headline gives the hard measure first, with how far the misses are out.
- Picks says "not an edge, and not advice ... the contracts the fit misses ... trading them
  lost".
- The Fit tab explains that the spread match is arranged, what the ceiling is, what the loss is
  and that the forward does not drift.
- "more" is a click, opens in place, and stays open.
- Spreads and Network are under Internals; Network says whom it is for.
- The unhedged far call is explained; "risk left" is on the Hedge plot; "days paid for" is gone
  from the Table.
- The tabs still agree on a trade.

Worse, or newly visible:

- The same quotes fitted twice give different picks: my put fell from the strongest near-the-money
  pick to a faint row. I could only see this because I came back.
- The settled status line no longer fits the window.
- With every "more" open there is again a good deal of small type; better hidden by default, and
  it is.
- Cut headers on Table and Stock.

## What still stops me from putting money on it

- The screen's own verdict: these are the fit's misses and trading them lost.
- An edge of two to five cents that changes by three cents when the fit is run again.
- 67% of quotes inside the market as the model's stated ceiling; half in the far expiries.
- A stock hedge no better than Black-Scholes, and none at all on the far options it picks.
- One stale close, one name; never seen live.
- Expiry-only results, no early exit, no multi-leg trades, no size, no commission taken off,
  European pricing of American options without dividends.
- No vega or theta.
- The one result that held, hedging with other options, is not on the screen.

What I would use it for today: the Chain hover and the Hedge tab, as a second opinion on a delta
and on the tail of a hedged short option. Not for prices, and the tool agrees.

## The ten things that most got in my way, worst first

1. Fitting the same quotes again changed the answer: my put went from average gain +0.048, gain / noise 3.5 (round 3) to +0.020, 1.5 and a faint row, and nothing on the screen warns that picks differ from fit to fit (`shots/101.png`).
2. The model's own stated ceiling is about two thirds of its quotes inside the market, 48% and 56% in the far expiries, and its history says the misses are the model's; the screen is honest and the model is not yet usable for prices (`shots/100.png`).
3. "noise", "gain / noise" and "reports 10 of 10" count only path sampling inside one fit, so they read as more confidence than there is.
4. Still one contract at the market's bid or ask held to expiry: no early exit, spreads, straddles or size; commission named but not taken off.
5. Green gains and blue "sell at bid" links on a page whose first words are "not an edge, and not advice" (`shots/101.png`).
6. The tall faint bars on Chain look like enormous volatilities until "more" is opened (`shots/095.png`).
7. The Fit tab's table cannot be read without its eight-line "more" paragraph, which is also where the most important admissions are.
8. No vega or theta, no rate shown, and the hedge by day only as a plot.
9. The settled status line is cut off at the right edge, and headers are cut on Table ("its worst 1 in...") and Stock (`shots/100.png`, `shots/103.png`).
10. Modeller's words remain on Stock and Internals' Spreads ("shock", "scale", "closure", "floor", "days paid for"), and Spreads lacks the "not needed" notice that Network has.
