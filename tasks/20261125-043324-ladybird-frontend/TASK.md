# Ladybird's GTK front end is gone upstream (2026-07-09): moving the pin means the Qt front end

- STATUS: OPEN
- PRIORITY: 60
- TAGS: ladybird,decision,0.1.9

Found by the Ladybird desktop agent (2026-11-25). Upstream removed the GTK port on 2026-07-09
(`6d34270e28` "UI: Remove the Gtk port", "entirely unmaintained"). Our pin, `48f845b3b` of
2026-06-14, predates it, and Dolly's Ladybird runs on that front end, on the page through GTK 4's
`dolly` backend and on X. So every feature upstream adds to its front ends (the bookmarks bar
first, which Qt has and GTK never had) has to be written in our patch, and moving the pin past
July means the Qt front end:
- Qt 6 (qtbase Widgets) as a package;
- its X11 platform plugin for the desktop;
- a platform plugin on `display@0` for the page, as the GDK backend is for GTK.

## Done when

Qt's cost on Dolly is measured: qtbase's size and build time, and a Qt Widgets window on X and
on the page. The choice between keeping our GTK front end and moving to Qt is then made, and
recorded here with the numbers.

## Decided (2026-11-25)

The owner, told the GTK port is gone upstream and that Qt's front end has the bookmarks bar: "Just use Qt then?" Ladybird moves to its Qt front end. No GTK bookmarks bar is written. The GTK front end stays what is served until Ladybird runs on Qt on the page and on X, with the same tests. Work: Qt 6 as a Dolly package with its X11 plugin and a `dolly` platform plugin on `display@0` (new agent); Ladybird's Qt front end over it (the Ladybird agent).

