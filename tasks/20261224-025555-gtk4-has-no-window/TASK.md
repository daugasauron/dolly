# GTK 4 programs cannot open a cher window: Donna and Ghostty have only the whole page or an X server

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: audit,gtk,x11,cher,parked

## State
Found by reading, 24 December 2026, at round/0.1.12 (edf841846). Not run. Nothing is changed. Named in one sentence of 20261224-020035; no task of its own until now.

## The finding
`demos/gtk/gdk4-dolly` (2,936 lines) takes the display's lease and draws on the page. It has no `/dev/win` (`git grep dev/win -- demos/gtk/gdk4-dolly` finds nothing), and no branch has one.
GTK 3's backend got it on `swarm/x11-gtk3-on-cher`: a page half and a window half behind one interface (`gdkpage-dolly.c`).

It holds up two programs, Donna and Ghostty (`gtk4-check` is the third, a test). Donna's tile on cher therefore starts an X server and fetches `xorg-server` and `xdotool` with it. For Ghostty there is a second terminal, the Mojo one.

## Ways to reconcile
1. Recommended: the same split as in GTK 3's, after that branch is merged, so that both follow one pattern. Rebuilds `gtk-build` and what stands on it, 278 minutes of building in sum, so together with taking X out of `gtk-build`.
2. Leave Donna on the page and drop Ghostty from the catalog. Then this needs no work, and X11 can go without it.

## Done when
`gtk4-check` and Donna open in a cher window in Chrome and Firefox, take keys, a menu and a paste, with no X server.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
