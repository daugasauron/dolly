# Round 9: the build to test

Address: http://127.0.0.1:9060/deep-hedger/

(A copy that does not change during the session, served by the user unit `dolly-dh-ui-serve`; its
folder and commit are in the last line of this note.)

## What changed since round 8's build

The model, by the owner's decision of 2026-11-22: how volatility clusters is no longer fitted to
the option quotes. It is read off the stock's own daily closes of the last fifteen years, and the
fit to the quotes holds it.

- **After a rally, after a fall, and how long a burst lasts** (round 8's items 1 and 6): these
  are now AAPL's own. In a 1,300-iteration fit: the next day's volatility +22% after a fall of two
  usual days and 0% after such a rise; a burst half gone in 17 days. Before, from the quotes:
  +42%, -4%, 11 days.
- **The old grey line** ("after a rise of more than two usual days' size ... +48%") is gone. It
  compared a large day with the twenty days before it, which mostly says that large days come in
  bursts; it was not the same measure as the model's line beside it. Measured the model's way,
  AAPL's volatility the day after a large rally is unchanged.
- **One day's distribution** (item 3): it now carries the smile's slope itself, so it leans to the
  left: one peak, a longer left tail. A day's skewness by period was -0.7 to -2.1 in that fit, its
  excess kurtosis 2.2 to 8.6.
- **Where a fit starts**: at the stock's usual day (about 30% a year for AAPL), the same for every
  expiry, not at each expiry's implied volatility. The first reports are rougher for it.
- **The fit to the quotes** is a little worse: the same share inside (67%), the misses a seventh
  larger, the far puts lower in the market's band, the 7- and 9-day risk reversals about half a
  point lower.

The screen: Fit waits until the stock's past days have loaded (a second or two after Load quotes),
and the status line says so. The Stock tab's white line and its "more" text say which numbers
come from the stock's past and which from the quotes. The Internals' Network tab has two groups
where it had three.

The commands: `ui open` now answers with a four-letter word that goes first in every other
command (HOW.md).

## What to ask the trader this round

Against the stock's history, as EXPECTATIONS.md asks: is the clustering now the stock's (after a
rally, after a fall, how long a burst lasts)? Is a day's distribution one a stock could have, now
that it leans left? What did the far wings and the short smiles lose or gain? And its ten least
realistic things again.

Folder: /home/daug/dev/dolly/work/dh-ui/build/dh-ui-evidence/frozen-11, commit d1336d737 of feature/dh-ui.
