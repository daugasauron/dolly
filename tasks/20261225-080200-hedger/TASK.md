# Hedger: the futures an option chain speaks of

- STATUS: OPEN
- PRIORITY: 50
- TAGS: demo,mojo,gpu

`demos/deep-hedger`: in go a day's bids and asks, out comes a law of the stock's futures under which
hedging each option costs what the market quotes. The hedger learns by itself; options hedge options
at the model's own quotes. Its page has a made-up chain; saved chains stay out of git.

## Found (25 December, natively on a PC's card; one day a chain)

- The price is an expected shortfall at one confidence level. Priced as a mean bill, nothing set how
  wide the model's spreads are; now the start does not matter (from a quarter to four times).
- The level that real quotes imply is small: with fewer than one in a hundred of the luckiest outcomes
  left out nine in ten spreads come out no wider than quoted.
- The tenth is my cut, not the owner's. The level is the one at which this hedger's cost fits the
  quotes, no statement about anybody's fear of risk: quotes made at 2.0 % are found as 2.6 % (2.9 %
  when a less practised hedger made them), and it hangs on the assumed half cent for the stock.
- The level moves while the hedger learns, and can lie at the lowest there is on the way. So where none
  fits the screen says "so far" until the 400 steps are over.
- Is the scatter of the expiries' levels noise? No. The way to tell: three seeds of 400 steps for every
  chain, with the practised hedger and with one that starts knowing nothing; an expiry comes back when
  its three levels lie within 1.5 times. On saved chains of four stocks nearly all do, and they follow
  the width of the quotes at the money, partly by construction. The control is the made-up chain, whose
  quotes all come from one level:

  | made up at 2.0 % | chain's level | lowest and highest expiry | come back |
  | --- | --- | --- | --- |
  | practised | 1.9 to 2.5 % | 2.4, 2.7 % | 7 of 7 |
  | knowing nothing | 2.4 to 3.2 % | 3.1, 3.3 % | 7 of 7 |

  Levels under half a percent do not agree between hedgers, others in one digit: the screen shows no more.
  The practised seeds all start from the same nets.
- The screen's sentence follows a share: whether most spreads out of the money are narrower than quoted.
  Under 0.2 % the chain's level changed manyfold with the stock's assumed cost, and the sentence says so.
- `monthly` in a chain's file names its monthly expiries; without the line the row says nothing of them.
- Neither gaps in the futures nor a limit by the day's volume explain the wide ones; both are out.
- A book chooses among eight contracts, not all: with all, spreads are up to a third narrower.

## The card's memory

Counted from the buffers, in MiB: the fit asks for 53 with the made-up chain and up to 64 with a larger
one, most of it the futures and books of a step; the picture for 7 more at 1920x1080. Half as many
futures and books take about half. Firefox lost its card ("Out of memory") once in two
plays, on a card that other programs used too. A browser says so by losing the device, not by refusing
a buffer: so the page says it, and goes on from the last step with half. Every step the nets, their moments and
the law come back with the report and are kept in a file (38 KB), since no one can say when a card goes.

## Off the scale

A bid below what an option is worth at once has no swing at all; it was drawn as none, a line that dived out
of its row. The line ends there now, and an arrow at the row's edge says that a price lies beyond.

## Open

- Asking a service for a day's quotes, on a click, waits for the owner's word. It was written, never made
  a request and is taken out again: `hedger-chain.mojo` and its caller, last in 73333ca7f. The compiler in
  Dolly stopped at a loop of it that the PC's takes (a `for` over a list of structs whose items are
  appended to another: "'lit.memcpy' op failed to verify"), and it wrote no `monthly`.
- The stock's cost, half a cent a share, is assumed. Tried from nothing to one cent: the pattern of the
  expiries stays; the chain's level of a cheap stock with narrow quotes changes manyfold, down to the
  lowest there is, a dear one's little.
- An expiry's level is high where its quotes are wide, partly by construction. On the one chain with volumes,
  volume says something beyond width; one chain on one day. So the screen speaks of width and not of
  trading.
