# Deep hedger, for the owner: the volatility start, the clustering parameters' form, the spread per expiry, where the smile's slope sits

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: dh

Raised by the deep hedger's developer agent with round 9's build (2026-11-23, feature/dh-ui
d1336d737), after reconciling THEORY.md with the owner's digest (work/dh-trader/OWNER-INPUT.md):

1. Should a path's volatility start from where the stock's last days left it (a short window of
   recent returns, allowed by the owner on 07-25, against historical returns as input on 09-07), or
   at the stock's usual level as now?
2. Are the volatility state's exponential-memory equation and its three numbers, read off the
   stock's history by likelihood, acceptable as the clustering parameters, or should they be
   "pure" moments, as asked on 07-25?
3. Should the spread stay one number per expiry, or be the network's output, as proposed on 11-18?
4. With the clustering taken from the stock's history (decision 34), the smile's slope has to
   come from somewhere else. In the model as it is, it sits in the shape of a single day, which
   then leans far more than the stock's own days do (the trader's first finding in rounds 9 and
   10). Where should it sit: in a day's shape as now, in the spread, or somewhere not tried?

   Measured for this question (2026-11-24; experiments, none of them in the model; AAPL's chain of
   2026-11-19 and its 3,742 days replayed, one seed, 1,300 iterations each, Chrome 156; the
   model of `feature/dh-ui` 47ea217e4 with one thing changed a column; sources in
   `work/dh-ui/build/dh-ui-evidence/edits/`, fits in `capture-r-NAME`, task dh-41):

   | | as it is | A: the charge by side | B: a day near the stock's own days | A and B (B's reference a histogram of the stock's calmed days) | C: a day held to the stock's own days | C and A |
   |---|---|---|---|---|---|---|
   | loss a contract, all | 0.117 | 0.110 | 0.125 | 0.122 | 0.375 | 0.384 |
   | loss, out of the money / the far ones | 0.209 / 0.377 | 0.195 / 0.337 | 0.222 / 0.306 | 0.216 / 0.294 | 0.660 / 0.619 | 0.674 / 0.631 |
   | bids and asks inside the market's | 67% | 67% | 68% | 68% | 68% | 67% |
   | a day's skewness by period, the state apart (the stock's own: -0.11) | -0.5 to -1.6 | -0.5 to -1.6 | -0.6 to -1.8 | -0.6 to -1.7 | -0.3 to -1.8 | -0.3 to -1.7 |
   | a day's excess kurtosis by period, the state apart (the stock's own: 3.4; 6.5 with its clustering) | 0.5 to 4.1 | 0.5 to 3.8 | 3.5 to 8.7 | 3.2 to 8.0 | 5.7 to 12.4 | 5.6 to 11.9 |
   | 25-delta butterfly, model's bid to ask: 21 days (market 0.4 to 0.3), 41 days (0.3 to 0.3) | 0.3 to 0.4, 0.2 to 0.2 | 0.3 to 0.4, 0.2 to 0.2 | 0.4 to 0.5, 0.3 to 0.3 | 0.4 to 0.5, 0.3 to 0.3 | 0.4 to 0.5, 0.3 to 0.4 | 0.4 to 0.5, 0.3 to 0.4 |
   | 25-delta risk reversal: 2 days (market 6.4 to 7.8), 41 days (5.1 to 5.2) | 5.3 to 5.7, 4.9 to 5.2 | 5.4 to 5.8, 4.9 to 5.2 | 4.8 to 5.3, 4.6 to 4.9 | 4.9 to 5.3, 4.6 to 4.9 | 3.7 to 4.2, 4.0 to 4.3 | 3.7 to 4.2, 4.0 to 4.3 |
   | far calls / far puts: where the model's middle is in the market's band (0 its bid, 1 its ask) | -0.07 / 0.20 | 0.01 / 0.23 | 0.08 / 0.31 | 0.11 / 0.37 | 0.32 / 0.15 | 0.40 / 0.21 |

   - **A, the charge by side.** A contract's charge is shared between its ask and its bid as
     its two books' loss sides are (the deviation of each book's residual above its mean), the
     whole charge unchanged. From the owner's "Hedging 1 and -1 should be fundamentally
     different things" (sig-mmd, 07-07) and "the uncertainly is buried in the spread" (07-06).
     A small gain everywhere, nothing lost; it takes none of the slope off a day's shape.
   - **B, a day near the stock's own days.** The loss term that kept a day's law near a normal
     one keeps it near Student's law with the 4.7 degrees of freedom the stock's own days have
     by their likelihood, at ten times the price (1.0 for 0.1). The days' tails, the long
     smiles' curvature and the far wings come to the market's; the slope is a third of a point
     lower; a day leans as much as before. (With a histogram of the stock's calmed days in
     Student's place, `r-stock`, the same to the second digit.)
   - **C, a day held to them** (the price at 10). A day's tails grow past the stock's, it
     still leans (-0.3 to -1.8), and the smile's slope falls a point (4.0 to 4.3 for the
     market's 5.1 to 5.2 at 41 days, 3.7 to 4.2 for 6.4 to 7.8 at 2); the loss triples. The
     charge by side does not bring the slope back.

   What the measurements say: the quotes' slope is in a day's shape because nothing else in
   the model can carry it; pressing a day toward the stock's own takes slope out of the smile
   before it takes the lean out of the day, and the spread's two sides, as tried here, do not
   carry it. The days' tails and the long curvature are another
   matter: B mends them at little cost. Not tried: a `lean` of the quotes' own beside the
   history's memory and answer to size (it would be a clustering parameter from the quotes,
   against decision 34); a second, slow state; a charge that depends on the path's state.

## The owner's answer (2026-11-24)

> I have no idea... this is a research question. It seems to be you're currently overfitting on
> apple, I want the next iterations to see how this model does on ther tickers, more/less liquid.

So these are research questions for the developer: measure, decide, record why in THEORY.md.
They go back to the owner only as a choice of the model's form with measurements on more than
one name. The next iterations fit and judge the model on other tickers, more and less liquid
than AAPL (with `dh-11`, the illiquid name never tested).

## Done when

Each question has a measured answer on AAPL and at least two other tickers, one less liquid,
recorded here and in THEORY.md, and the model follows it.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 24 November. The deep hedger ships as it is in v0.1.10; its open questions stay above for when it resumes.
