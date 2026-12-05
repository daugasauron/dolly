# Ladybird's GTK front end is gone upstream (2026-07-09): moving the pin means the Qt front end

- STATUS: CLOSED
- PRIORITY: 60
- TAGS: ladybird,decision

## Closed, 5 December 2026

Measured and decided: Qt's cost is in `20261125-045228-qt` (closed 25 November: qtbase builds in
647 s in a session, 110 MB installed, a Qt Widgets window passing on the page and on X in both
browsers), and the owner chose Qt (25 November). `feature/qt`, `port/ladybird` and
`port/ladybird-next` are in main; Ladybird builds `UI/Qt/Ladybird` over the `qtbase` package
(`demos/ladybird/Dollyfile-ladybird`), and round 5 passed `ladybird-browser.mjs` and
`ladybird-app-browser.mjs` in Chromium and Firefox (`work/night-1201/build/round-seed5-demos.log`).
Moving the pin past 2026-07-09 was not this task's done-when; the estimate above (2 to 3 days,
high risk) is its only record, and no task carries it.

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


## Decision (integrator, 2026-11-26 00:15): the pin stays at 48f845b3b for 0.1.9

The Ladybird agent measured moving to upstream master 17201b00 (2026-11-25):
- ladybird-dolly.patch: 100 of 143 hunks fail at fuzz 0 and 31 at fuzz 3. The failures sit in
  what the threads model rests on: TransportSocket, FlyString, LibGC's allocators, VM, AnonymousBuffer,
  IPC's Connection and Decoder, the event loop. Eleven patched files are gone upstream.
- Upstream has new helpers (Hub, ProcessReaper, MediaServer, VideoDecoderServer, AudioServer,
  SystemProbe, WebRTCClient), no WebWorker service, and a LibWasm split into Engine, Interpreter and
  JIT.
- dolly-thread-local.py finds 178 statics, against 320 at the pin.
- New dependencies: llvm-libc's headers, zmij and qtpositioning.

The estimate is 2–3 days at high risk. For 0.1.9 Ladybird stays on the pin with targeted backports
(as 394312ab5a and 5aac297558 were). Moving the pin is its own workstream after the release,
starting with the IPC, GC and string changes.
