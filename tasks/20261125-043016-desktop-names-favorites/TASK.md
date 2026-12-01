# Desktop: apps named Ladybird and Ghostty, and Ladybird's toolbar has CORS-friendly favorites by default

- STATUS: CLOSED
- PRIORITY: 230
- TAGS: feature,desktop,ladybird,owner,0.1.9

The owner (2026-11-25, after trying Ladybird): "Ladybird is AWESOME! On the riced desktop, I want to
name apps appropriately.. it should be Ladybird and Ghostty not browser and terminal. Also, I want
to have some favorites saved by default in the toolbar of these websites that are CORS friendly."

The CORS-friendly sites are listed in `20261124-220902-ladybird-app` (checked 2026-11-25).

## Done when

- On the `desktop` image, every place that names the two programs says Ladybird and Ghostty: the
  taskbar's buttons, the desktop's launchers, IceWM's menu and the README's key table.
- Ladybird, in the desktop and in `ladybird-browser`, opens with favorites in its toolbar: a few of
  the CORS-friendly sites that load whole, slopshare.dev first. A click on one opens its site.
- The desktop and app tests check the names and a favorite's click in Chromium and Firefox.

## Closed (1 December 2026)

Released in v0.1.9 (tag on `99f462dbf`, round 019z2, https://github.com/daugasauron/dolly/releases/tag/v0.1.9): the desktop names Ladybird and Ghostty; Ladybird's bookmarks bar holds sites that load whole, slopshare.dev first; the app and desktop tests passed in the round.
