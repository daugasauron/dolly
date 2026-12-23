# Mousepad's window under cher stops for good after a few menus

- STATUS: OPEN
- PRIORITY: 90
- TAGS: cher,gtk,release,0.1.12

- On `swarm/x11-gtk3-on-cher` (GTK 3 without an X server, not released), Mousepad's window stopped in 4 of 14 sessions after a few menus,
  in Chrome and in Firefox: clicks reach the page, no menu opens, the caret stands still. Cause unknown. Swarm agent 07, 23 December.
- Not known: whether Mousepad or cher stops, and whether 0.1.11 or the 0.1.12 candidates, where GTK runs through the X server, can do the
  same. That is tested first, on `swarm/next-0.1.12-keys`.
- The branch's test had passed 10 of 10 in Chrome: it opens one menu. A session with many menus becomes a test of its own.
- 0.1.12 did not freeze: 54 sessions of 60 menus on `swarm/next-0.1.12-keys` (f7c0de098), Mousepad through the X server 14 of 14 and enya
  13 of 13 in each browser. So the release is not held for this. Not tried: programs drawn on the card, Pi's, whitney's and adele's
  popups, longer sessions, `next-0.1.12-full`.
- On the branch, 5 of 8 sessions of up to 250 menus froze. cher goes on working; Mousepad answers nothing and seems to run in circles.
  The channel between them is not proven innocent. A trace of the frozen program is being taken.
- Done when the cause is known, the many-menus test passes ten times in both browsers, and the candidates are shown not to have it.
