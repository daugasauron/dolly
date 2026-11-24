# GTK applications standalone as well as on X: a GDK backend on display@0 and input@0, chosen at start

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: gtk,display

The owner (2026-11-23): "Regarding chromium, and dolly apps in general, ideally they can run both
'standalone' and also through X, using the same 'base'." One build of a program that either draws
straight to the page (`display@0`, `input@0`) or is a window on Dolly's X server, chosen at start.

## What the GTK apps agent found (2026-11-23, `feature/gtk-apps`, its task "Standalone and X from one build")

- GDK already chooses its backend at start (`GDK_BACKEND`): one build serving both is how GTK is
  meant to work, and no application would change.
- GTK's Broadway backend does not fit as it is: `broadwayd` is a web server sending drawing over a
  WebSocket to its own script and canvas, a path around `display@0` and the HTTP broker.
- The fitting one is a GDK backend on `display@0`/`input@0`. Broadway gives its size: 8,940 lines of
  C for GTK 3.24.52 and 8,162 for GTK 4.24.1 (x11 is about 28,000, wayland about 20,000). The two
  GDKs differ, so it is written twice. The work is that menus, combo boxes, tooltips and dialogs are
  separate toplevels the backend composites, stacks and focuses itself.
- What exists today: a GTK program with a private Xsdl and no window manager is already one build
  that runs alone, at the cost of the server's process and frame path.
- What standalone would buy: a frame under X waits for the server's input poll and damage copy
  before the page's animation frame; a backend presenting its own surface would lose those two
  (measured by the X11 desktop agent's latency work).

Nothing was built to measure the backend itself.

## The owner's decision (2026-11-24)

Asked whether a Dolly GDK backend is worth writing, against a private Xsdl per standalone GTK
program, the owner answered "Yes". GTK 3 first, since the desktop's applications use it; GTK 4
after, measured the same way.

## Done when

The owner's decision is recorded. If it is to build: one GTK application (Mousepad) runs from the
same package standalone and on the X desktop, chosen by `GDK_BACKEND`, with a browser test of both
in Chromium and Firefox.

## Done (2026-11-24)

Built: GDK 3's `dolly` backend (`demos/gtk/gdk-dolly/`, task `20261123-230512-gdk-dolly`).
`demos/gtk-apps/test/gtk-standalone-browser.mjs` passed in Chromium and Firefox on 2026-11-24 at
20:42: the same Mousepad package alone on the page (`GDK_BACKEND=dolly`, the default image) and as
a window on x11-desktop (`GDK_BACKEND=x11`). The rest of the work (measurements, the other
applications, GTK 4) goes on in that task.
