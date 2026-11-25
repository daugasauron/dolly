# Round 7: the build to test

Address: http://127.0.0.1:9060/deep-hedger/

(A copy that does not change during the session, served by the user unit `dolly-dh-ui-serve`; its
folder and commit are in the last line of this note.)

## What changed since round 6's build

The model
- **The forward** (round 6's item 5, round 5's 8): the model's stock is now held to the forward
  the quotes imply by put-call parity. The Fit tab's "model's" forward shows the quotes' own, to
  the cent, where it was 4 to 21 cents over. No interest rate or dividend is modelled.
- **The volatility's memory and its answer to a fall** (items 1 and 2): the fit now starts from a
  memory of 0.97 a day where it started from 0.90, and settles near 0.956: a burst is half gone
  in about two weeks where it was a week, and the next day's volatility after a fall of two usual
  sizes is +33% to +39% where it was +53% to +67%. The quotes fit either as well.

The screen
- **The stock's own history** (asked for in rounds 5 and 6), on the Stock tab, in grey: a line
  above the plots with how AAPL's own moves answered a large fall and a large rise over fifteen
  years, beside the model's line; and two rows under the table with AAPL's own days of the last
  one and two years, in the model's columns. They are for the eye; the model does not see them.
- **Vega and theta** (item 8): the explanation no longer offers substitutes. It says that nothing
  on the screen does their job, and why.
- Hedge: the line under each plot's title is shorter and the risk left has a line of its own, so
  that three contracts abreast do not overprint.

## What to ask the trader this round

The same five realism items. Besides: with AAPL's own days beside the model's, which of the
model's figures are now off, and by how much; whether the answer to a rise (the model lowers
volatility a little after a large rise, AAPL's own rose) matters to it; whether the forward is
right; whether the vega and theta explanation is one it accepts as honest.

Folder: /home/daug/dev/dolly/work/dh-ui/build/dh-ui-evidence/frozen-9, commit f446b3862 of feature/dh-ui.
