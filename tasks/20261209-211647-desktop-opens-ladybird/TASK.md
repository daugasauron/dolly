# The desktop opens Ladybird at start, at the current release's demos page

- STATUS: OPEN
- PRIORITY: 270
- TAGS: desktop,ladybird,0.1.11

## State (9 December 2026)

Open. The owner, 9 December: "when opening the desktop I want ladybird to be launched by default and
I want the demo video page of the current release to be the homepage."

Now: the desktop (demos/desktop/Dollyfile-desktop) starts with no window; Ladybird is a desktop icon,
its home page `https://slopshare.dev/` (`newTabPageURL` in ~/.config/Ladybird/Settings.json). The
release's demos page is `/vX.Y.Z/agents/` on slopshare.dev ("Demos — Dolly": v0.1.10's has 70
videos).

To decide: how the home page names the current release (the version the image is built for, or a
stable address on slopshare.dev that always shows the newest release's demos), and how Ladybird
starts with the session (IceWM's startup) without delaying the desktop's first frame.

## Done when

- Opening the desktop shows Ladybird's window at the current release's demos page, with the desktop
  usable while it loads; closing it leaves the desktop as before, and its icon opens it again.
- The desktop's first frame and its tests' times measured before and after, recorded here.
- The desktop's tests cover it, 10 of 10 alone per browser.
