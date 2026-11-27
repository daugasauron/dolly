# Round 3: a trader's third session with the deep hedger

One sitting, about 20 minutes at the screen, at http://127.0.0.1:9060/deep-hedger/. AAPL only, no
marketdata.app token. Nobody told me what had changed; what follows is what the screen showed.

Short answer: all five tasks done without getting stuck, and the two extra questions have clear
answers. The round 2 trade now reads the same on every tab that shows it. The screen mostly
explains itself. I still would not put money on it, and the reasons are now almost all about the
model and the evidence, not about the screen.

## The five tasks

### 1. Show AAPL's options and the tool's own prices: managed, about 5 minutes, nearly all waiting

- Same start as round 2: "none needed for AAPL", "Load quotes", then "AAPL at $349.17, quotes of
  Thu Nov 19 21:00 UTC, 33 hours old (without a token the service gives the last session's close,
  not live quotes). 208 contracts of 8 expiries are kept." and "Fit gives the model's prices."
  (`shots/073.png`).
- After "Fit" the status says "Just started: these are not fitted prices yet." (`shots/074.png`).
  Round 2's early lines looked like prices; now I am told they are not.
- Later "Getting worse." at iteration 460 (`shots/076.png`), then at 660 "Settled: it is no
  longer improving; the numbers still move with each report's paths, and Pause holds them still."
  (`shots/077.png`). About four and a half minutes, as before. "Getting worse" with no advice
  made me wonder whether to stop; I waited and it settled.
- The long grey paragraphs are gone. Each tab has one or two lines and a "[more]" at the left.
  I clicked "[more]" twice and nothing happened; it opens when the pointer rests on it
  (`shots/078.png`), and then it lies over the first rows of the table beneath.
- "Start over" now stands apart from "Pause" and "Quit". Good.
- The Table (`shots/082.png`) is as in round 2, with "days paid for" now "< 0.01" or "> expiry"
  where it used to print "5e-05".

### 2. Find what is cheap or dear, choose a trade: managed, about 2 minutes

- Picks (`shots/077.png`, `shots/079.png`): the weak rows are now printed faint (those within
  twice their noise or not steady over the reports), so the four to seven that count stand out.
  "the same, bp" is now "in bp of stock". Clearer.
- The list is what it was: sell the Jan 15 430 call at 0.07 for +0.032, the Jan 15 410 call at
  0.30 for +0.026, the Dec 18 400 call at 0.10 for +0.010, and one near the money.
- I chose the same trade again: sell the Nov 23 342.5 put at the 1.53 bid. "break-even 1.482,
  average gain +0.048, in bp of stock +1.36, risk 1.951, noise 0.014, gain / noise 3.5, reports
  10 of 10, near the money yes".
- Something I only saw this round, on the Table: for this put "model bid 1.424, model ask 1.528,
  inside: neither". The model's whole quote sits under the market's 1.53 bid. So the best pick is
  a contract the model fails to fit. Whether that is the market being dear or the model being
  wrong there, the screen cannot tell me, and the history table says to bet on the second.

### 3. How it would hedge the trade and what it risks: managed, about 3 minutes

- Paused, clicked the pick, opened Hedge (`shots/080.png`). Title: "Nov 23 342.5 put sold: stock
  held, now -0.36 (Black delta -0.25)". New line under it: "were the stock 1% lower today: -0.45
  (Black -0.37); 1% higher: -0.25 (Black -0.16)". That is the gamma I asked for, in the form I
  would use it: about 10 shares per contract per 1% move, the same as Black's, on a hedge that
  sits 9 to 11 shares shorter than Black throughout.
- The day axis now ends at 1, so the plot is full. Legend is simply "bright: paths that end in
  the money; faint: paths that end out of it".
- Risk: "sell at bid 1.53: average +0.048 (noise 0.014), worst 1 in 20 -4.85"; "buy at ask 1.80:
  average -0.330 (noise 0.014), worst 1 in 20 -3.41".
- "[more]" on Hedge answers my round 2 question about the noise: "The averages and their noise
  are the report's, over its twenty batches of paths, the same numbers as on the Table and Picks
  tabs; the histogram is the last of those batches" (`shots/081.png`). So about twenty thousand
  paths behind the average, and a risk of 1.95 over the root of that is 0.014. It adds up.
- Still to find: vega and theta, and the holding by day as numbers. Results are to expiry only.
- The Jan 15 410 call sold still shows "stock held, now -0.01 (Black delta +0.03)" and "1% lower:
  -0.01; 1% higher: -0.01 (Black +0.04)" (`shots/085.png`). Short a share against a sold call,
  and it does not move with the stock. In plain words the model does not hedge that call at the
  start. It is one of its picks. No explanation on the screen.

### 4. Would I trust the prices: judged in about 5 minutes; still no, but I now know where

- The headline changed its measure. Round 2: "66% of the model's bids and asks inside the
  market". Now: "96% of the model's break-evens inside the market's bid and ask". It reads far
  better, and it is a different, easier test: the middle of the model's quote inside the market,
  not the quote itself. The Fit tab shows both side by side (`shots/084.png`): "break-evens in
  96%", "bid, ask in 65%". The old number has not moved. A colleague reading only the status
  line would think the fit had improved by thirty points. It has not.
- By expiry, "bid, ask in": 73%, 77%, 75%, 63%, 65%, 62%, 50%, 54%. Break-evens: 88% for Nov 23
  and Dec 18, 90% for Jan 15, 98 to 100% elsewhere.
- The spread comparison is now split, and that settles my round 2 complaint: "spread, OTM 0.374,
  model's 0.367" against "spread, ITM 2.488, model's 0.340". Out of the money the model's spread
  matches the market's on average, expiry by expiry within a few cents except Nov 23 (0.132
  against 0.078). In the money it is a seventh. I can accept that: in-the-money width at the
  close is not hedging cost, and the tool no longer pretends to explain it.
- Spreads tab (`shots/086.png`): "off by a factor of 1.65 / 1.64 / 1.81". Contract by contract the
  spread is still half again out, even where the averages agree.
- The loss plot on the Fit tab is a saw between about 0.18 and 0.67 from iteration 100 to 680 and
  ends on an upstroke. "Settled" means it stopped getting better, not that it is steady.
- The history table is unchanged, and so is its verdict: the picks lost out of sample, the stock
  hedge was no better than Black-Scholes.

### 5. Anything else

- SPY without a token: the red message as before, now wrapped onto two lines so I can read all
  of it, and the symbol box went back to AAPL (`shots/087.png`). Nothing misleading left there.
- The expiry choice carries from tab to tab, and the selected contract is ringed on the Spreads
  plots. I could follow one option across the tool.
- A commission is now mentioned: "a commission of 65 cents a contract would take 0.0065 off".
  Stated, not applied. It would wipe out the faint picks and a quarter of the Dec 18 400 call.
- Still one contract at a time, at the market's bid or ask, held to expiry. The straddle hedged
  with other options, the one result that held in history, is still only a row in a table.
- "Network" is still a tab. I did not open it.

## 6. The round 2 trade across every tab: do they agree now? Yes

Selling the Nov 23 342.5 put at 1.53, fit paused at iteration 700:

| where | average | noise | worst 1 in 20 | other |
|---|---|---|---|---|
| Picks (`shots/079.png`) | +0.048 | 0.014 | not shown | break-even 1.482, risk 1.951 |
| Table (`shots/082.png`) | +0.048 | not shown | -4.847 | model 1.424 / 1.528, hedge cost 0.013, risk left 45% |
| Hedge (`shots/080.png`) | +0.048 | 0.014 | -4.85 | stock held -0.36 |
| Chain hover (`shots/083.png`) | +0.048 | not shown | -4.85 | break-even to sell 1.482, model 1.424 / 1.528, risk left 45%, hedge cost 0.013 |

The buy side agrees too: -0.330 and -3.41 on Table, Hedge and Chain. 1.53 less the 1.482
break-even is 0.048, so the numbers also agree with each other. The second contract, the Jan 15
410 call, reads +0.026 with noise 0.008 on both Picks and Hedge. Round 2's worst item is fixed.

Two small things: the Hedge tab's short line says "over the paths of the report's last batch",
which is true of the histogram and not of the averages printed on it; only "[more]" sorts that
out. And the histogram's own average line need not sit at +0.048 for that reason.

## 7. Does the screen explain itself to a colleague who has not used it?

Mostly yes. I would hand it to a colleague with three sentences of warning and no more.

Where it does:

- The top three lines say what the data is, how old, what the fit is doing and what is selected.
- Chain, Table, Picks and Hedge each say in a line what question they answer.
- The hover box on a strike is a whole option in eight lines: market, model, break-evens, risk
  charge, risk left, Black delta, both trades' results.
- Picks opens with "not advice: on AAPL's history such picks did not hold up".
- "worst 1 in 20", "break-even", "stock held", "inside", "noise" are each defined where used.

Where it still does not:

- "96% of the model's break-evens inside" as the headline, without the 65% beside it.
- "[more]" looks like something to click; it is something to point at, and it covers the table.
- Spreads: "closures", "a chain of dealers", "floor 2.0 cents", "off by a factor of 1.64 (the
  nearest)", "charge: 0.018 of the risk to expiry", and a right-hand plot of dots on a scale from
  0.0001 to 100. A colleague would skip this tab; I nearly did.
- "days paid for" and "charge / risk to expiry" on the Fit tab. I can recite the definition and
  still not use the number.
- "risk left" over 100% is explained only under "[more]" on the Table.
- A sold call hedged at -0.01 with nothing said.
- The history table: "bp a trade", "two seeds", "+0.24, -0.18", "THEORY.md, section 8". The
  sentence under it is plain; the table is not, and it names a file I cannot open.
- Why "Settled" and "Getting worse" can follow each other.
- Network. A colleague will open it and wonder what he is meant to do with it.

## Words, numbers and colours I could not read, and my guess

- "charge / risk to expiry" (0.018, 0.041, 0.12, 0.17 ...): guess, how much of one standard
  deviation of the leftover hedging risk the model adds to each side of its quote. Why it is 0.17
  for Dec 02 and 0.031 for Jan 15 I cannot say.
- "(the nearest)" after one of the three spread explanations: guess, the one that fits best and
  is therefore used for the model's quotes. It was "a chain of dealers" in round 2 and "held to
  expiry" now; nothing says what follows from the change.
- "floor 0.0 cents / 2.0 cents / 6.0 cents": a minimum spread fitted under each explanation.
- "discount 0.9992": discount factor to expiry; from it I can back out a rate, which the tool
  never states.
- "forward 349.46, model's 349.57": the model's forward is 5 to 54 cents over the market's,
  growing with expiry (351.62 against 352.16 for Jan 15). Guess: a small drift the fit has
  learned. Half a dollar on the forward is not small for a January call.
- The loss plot's scale (0.183 to 2.46): no idea what is good.
- Colours as in round 2: blue is the model's bid and "sell at bid", orange the model's ask and
  "buy at ask", green a gain, faint rows weak picks. No trouble this time.
- "GPU: nvidia blackwell · no shader-f16": still there on the first screen.

## Better and worse since round 2

Better:

- One trade, one set of numbers on Picks, Table, Hedge and the Chain hover.
- Hedge shows the holding 1% down and 1% up beside Black's; the day axis is right; the legend is
  two words.
- Spreads compared out of the money and in it, separately; out of the money they match.
- Weak picks are faint; "in bp of stock" replaces "the same, bp".
- Short text with "[more]"; "< 0.01" for "5e-05"; "Just started: these are not fitted prices yet";
  "Start over" moved away; SPY error readable and the symbol box restored.
- Commission named, with its size.

Worse, or newly visible:

- The headline measure is now the easier one (96%); the harder one (65%) is on the Fit tab only.
- "[more]" needs the pointer, not a click, and covers what it explains.
- The best pick turns out to be a contract whose model quote is wholly outside the market
  ("inside: neither").
- "Getting worse." appears without advice.

## What still stops me from putting money on it

- The tool's own history: picks lost out of sample; stock hedge no better than Black-Scholes.
- Only 65% of the model's quotes inside the market, 50 to 54% in the two furthest expiries.
- The picks are where the model fits worst or does not hedge (risk left over 75%, a call held at
  -0.01), and they are worth one to five cents before a 0.65 cent commission and my exit.
- I have only seen a stale close for one name. No live chain, no second symbol.
- Held to expiry only; no early exit, no spread or straddle, no size.
- American options priced as European, no dividend, deep in-the-money puts left out.
- The model's forward drifts away from the market's by up to 54 cents.
- No vega or theta, so I cannot set the model's position against my book.
- The one result that held, hedging with other options, cannot be seen or tried.

## The ten things that most got in my way, worst first

1. The tool's own history still says its picks lost out of sample and its stock hedge was no better than Black-Scholes; nothing on the screen gives me a reason to think today is different (`shots/077.png`).
2. The headline now reads "96% of the model's break-evens inside", an easier test than round 2's; the comparable figure is still 65%, 50% for Dec 31, and is on the Fit tab only (`shots/084.png`).
3. The best pick, my put, is a contract the model does not fit: model 1.424 / 1.528, "inside: neither", against a 1.53 bid (`shots/082.png`).
4. A sold Jan 15 410 call is held at -0.01 shares against Black's +0.03 and does not move with the stock: one of the picks is unhedged at the start, unexplained (`shots/085.png`).
5. Everything is one contract at the market's bid or ask held to expiry: no exit before expiry, no spreads or straddles, no size, commission named but not taken off.
6. Stale close for AAPL only; I have not seen it fit a live chain or another name (`shots/073.png`, `shots/087.png`).
7. Contract by contract the model's spread is still "off by a factor of 1.64" at best, and the Spreads tab remains the one I cannot use (`shots/086.png`).
8. No vega or theta and no table of the hedge by day; delta and its 1% moves are there now.
9. "[more]" looks clickable but opens on pointing, and then covers the top of the table it explains (`shots/078.png`).
10. Leftover wording: "closure", "chain of dealers", "charge / risk to expiry", "days paid for", "Getting worse." with no advice, the history table's "bp a trade" and "THEORY.md", and the Network tab.
