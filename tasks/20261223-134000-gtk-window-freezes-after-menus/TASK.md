# Mousepad's window under cher stops for good after a few menus

- STATUS: OPEN
- PRIORITY: 90
- TAGS: cher,gtk,release,0.1.12

- On `swarm/x11-gtk3-on-cher` (GTK 3 without an X server, not released), Mousepad's window stopped in 4 of 14 sessions after a few menus,
  in Chrome and in Firefox: clicks reach the page, no menu opens, the caret stands still. Cause unknown. Swarm agent 07, 23 December.
- Not known: whether Mousepad or cher stops, and whether 0.1.11 or the 0.1.12 candidates, where GTK runs through the X server, can do the
  same. That is tested first, on `swarm/next-0.1.12-keys`.
- The branch's test had passed 10 of 10 in Chrome: it opens one menu. A session with many menus becomes a test of its own.
- Done when the cause is known, the many-menus test passes ten times in both browsers, and the candidates are shown not to have it.
