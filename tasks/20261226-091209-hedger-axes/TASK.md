# Deep hedger: numbers on the axes

- STATUS: CLOSED
- PRIORITY: 325
- TAGS: release,demos

## The owner's words, 26 December 2026

> For deep hedger, I like the simplicity, but there needs to be numbers on the axis somehow, maybe only on hover or something.

## State, 26 December 2026

Not begun. First in charge: dh.

A few quiet numbers at the axes, and the exact values at the point under the mouse or finger. The simplicity stays.

## 26 December, 10:00: written, on http://127.0.0.1:9523/hedger-saved/

Always there, small: each date's lowest and highest strike with today's stock price between them, and the top price of each picture in the last row. At the pointer a thin line to each axis with the exact value: day and stock (dollars and percent), strike and volatility, stock and option price. Played in Chrome and Firefox at PC size and by finger at phone size in Chrome; the hedger's own test passes in both browsers. Letting go clears the numbers, seen by finger at phone size (629b64314).

For the release: `fix/hedger-axes` 56b852f6b, the same files under demos/deep-hedger. Not yet built there.

## Done when

Pictures at PC and phone size; every number is the model's own.

The owner's whole message and the plan: 20261226-091200-owner-comments-release.

## Closed, 26 December 2026

Done on the local copy; the deep hedger left the release (the owner, 26 December, 18:12) and stays local.
