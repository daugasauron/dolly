# Mousepad's window under cher stops for good after a few menus

- STATUS: CLOSED
- PRIORITY: 60
- TAGS: cher,gtk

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
- Complete for 0.1.12: 56 sessions of 60 menus, 14 each for Mousepad and enya in each browser, none froze.
- Cause, shown by a diagnostic build: GDK pauses its events while it paints. A click or key arriving then made the branch's GDK backend report
  "something to read" again and again, above the paint's priority, so the paint's timer never ran (7 seconds overdue). Only the branch's own
  backend; not cher, the kernel's channel or 0.1.12.
- The fix is committed on `swarm/x11-gtk3-on-cher`, not built or tested yet: it polls as GDK's X11 backend does, and not while events are
  paused. A test of 100 menus with a moving pointer first has to fail on the faulty build.
- Fixed and tested (f1e2b23c0, agent 07's runs): the menus test fails on the build before the fix in 6 of 6 runs, by the tenth menu at the
  latest; with the fix 10 of 10 in Chrome and in Firefox, 2,000 menus. Mousepad's editing and Evince's pages 10 of 10 in each as well.
  cher drew on the CPU in every run.
- Not for 0.1.12: the branch changes how every GTK 3 program opens in the workspace, and only Mousepad and Evince are built and tested.
  Galculator, GPicView, Geany, NetSurf, PCManFM, the workspace and the landing are not built.
- Done when the cause is known, the many-menus test passes ten times in both browsers, and the candidates are shown not to have it.
