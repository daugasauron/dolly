# The core's and the demos' browser tests have two launchers, and each demo its own waiting and pixel reading

- STATUS: CLOSED
- PRIORITY: 130
- TAGS: audit,test,ports,parked

## State
Found by reading, 24 December 2026, at main e9130c6ac (the code is 069e5a4c0's). Not run. Nothing is changed. Task 20261223-020600-tests-ignore-the-browser-asked is one result of it and stays its own.

## The finding
- **Opening an image** is written twice, `openImage` in `test/browser.mjs:111` and in `demos/browser.mjs:44`: the same prompt pattern (`:83` and
  `:24`), the same wait for `dollyStatus`, the same `submit`. They differ by accident: the default time is 30 s in one and 60 s in the other, and
  only the first knows WebKit, modules and relays; only the second devices and clipboard permission.
- **Which browser** is asked in three ways: words of the command line (`browserTest`), `DOLLY_BROWSER` with a process each (`demos/browsers.mjs`),
  and an option of `demoTest`.
- **Own launches** beside both, each with flags of its own: ten files in `demos/` (blender-gpu, gpu-desktop, godot-flyover, godot-gpu, slopyard, wordcraft-gpu,
  interview, corp-workspace, 0ad-engine, 0ad-shaders) and six in `test/` (gpu-indicator, gpu-render, gpu-starved, npm, pointer, thread-workers). Some need
  it (a server that is not ours, a GPU window).
- **Waiting until something holds**: a function `until` is defined 16 times with at least five orders of arguments, among them the desktop (three files), gtk, gtk-apps, qt,
  ladybird, landing, wine, rclone, cyndi and cher. `delay` or `sleep` again in eleven files though `demos/browser.mjs:29` exports it.
- **Is this colour on the screen**: `near`, `seen`, `shows` or `pixels` in cher, cyndi, desktop-browser, desktop-window-browser, gpu-desktop and feel-measure, with
  tolerances of 8, 12 and 30.

The cost: a fix reaches one copy (the browser that was asked for is one case), and a new demo's test copies the nearest neighbour.

## Ways to reconcile
1. Recommended: `openImage` is one function in `test/browser.mjs` with the union of the options; `demos/browser.mjs` keeps `demoTest` and imports it (demos may use the core).
   `until(what, check, timeout)` and `pixels(page, colours, box)` of `demos/cher/test/windows.mjs:28-50` move to `demos/browser.mjs`, and a demo's copy goes when its
   file is touched. No image is rebuilt. Do the desktop's last or never: its tests go with X11 (20261224-020035-without-x11).
2. Only `until` and `delay`, which is a morning's mechanical work.

## Done when
One function opens an image, and `git grep "function until"` finds one definition outside the desktop's tests.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
