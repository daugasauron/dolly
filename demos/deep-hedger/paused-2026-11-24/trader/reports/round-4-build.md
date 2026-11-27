# Round 4: the build to test

Address: http://127.0.0.1:9060/deep-hedger/

(A copy that does not change during the session: `work/dh-ui/build/dh-ui-evidence/frozen-5`, served by the user unit `dolly-dh-ui-serve`. It is `feature/dh-ui` at 05b6e3a05.)

## What changed since round 3's build

From round 3's ten
1. Unchanged: the history is the model's evidence. The Picks tab now says first what its rows
   are: "Where the model disagrees with the market: not an edge, and not advice. [...] these are
   the contracts the fit misses. On AAPL's history, trading them lost".
2. The line under the buttons has both figures: the share of the model's bids and asks inside the
   market's, how far the others are out, and the share of its break-evens.
3. Said on the Picks tab (above): a pick is by definition a contract the model's break-even does
   not fit.
4. Under a hedge plot's title, after the 1% moves: the risk left. The tab's definitions say that
   far from the money the model holds next to nothing where Black holds a few hundredths.
5, 6, 8. Unchanged.
7. Spreads is no longer a tab of its own: it and Network are two tabs under one last tab,
   "Internals". "Closure", "chain of dealers", "floor", "charge / risk to expiry" and "days paid
   for" appear on no other tab (the Table and the Fit tab lost those columns).
9. "more" is a button: a click opens the tab's definitions under its line and pushes the content
   down; "less" closes them.
10. "Getting worse." became "The loss rose over the last reports, as it does between falls: wait
    for Settled." The history's table no longer names THEORY.md or seeds, and says what bp is. The
    Fit tab's column "model's" forward is "paths' mean", and its definitions say why it is off the
    forward (sampling noise, not drift).

## What to ask the trader this round

The same five tasks and the newcomer's question. Besides: whether "more" is found and does what
is expected; whether the Picks tab's first words are plain enough; whether anything a trader
needs went missing with the Spreads tab.
