# Ladybird running smoothly: its own application image, on X11 too, and a default application next to Ghostty on the desktop

- STATUS: OPEN
- PRIORITY: 240
- TAGS: feature,ladybird,desktop,owner,0.1.9

The owner (2026-11-25, morning): "Your main goal today is to get ladybird running smoothly. I want
it as a separate application image and it should also run in X11, I want to add it as a default
application next to ghostty on the desktop. Slopshare.dev should be the homepage." With `20261124-215235-ladybird-owner-1125` (slopshare.dev
must open; dark by default).

Split: the Ladybird agent (`port/ladybird`) makes the browser itself smooth (the owner's flow, links, the
URL bar, scrolling, input, speed). A second agent (`feature/ladybird-desktop`) makes the application
image, the X11 path and the desktop's default application.

## Done when

In Chromium and Firefox, each by a browser test:
- Opening the `ladybird` application image shows Ladybird's window straight on the page, dark, with its
  home page, slopshare.dev, loaded; a link click and a typed URL load pages (slopshare.dev among them).
- On the X11 desktop, Ladybird runs as an X window (`GDK_BACKEND=x11`) with the same checks.
- The `desktop` image has Ladybird installed beside Ghostty, with a taskbar button, a desktop icon and
  IceWM's menu entry, and the README's key table names how to start it.
- Input to frame, a scroll and a page load are measured against Ghostty's and amy-gui's numbers.
