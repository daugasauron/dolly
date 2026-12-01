# Emacs in amy's application list on the desktop, with an icon next to Neovim

- STATUS: CLOSED
- PRIORITY: 250
- TAGS: emacs,amy,desktop

The owner (2026-12-01): "I want to add emacs as an application on the desktop." Then: "Don't add
emacs by defauilt, it should just show up in the amy package manager application list with an
icon next to neovim."

So the `desktop` image does not preinstall it. `emacs-gtk` (demos/gtk-apps/Dollyfile-emacs-gtk,
GNU Emacs 31.1 in a GTK 3 window, with its `.desktop` file) is an amy package today.

## Done when

On the desktop, amy-gui's application list shows Emacs with its own icon beside Neovim; installing
it from there starts it in a window; a desktop test does that in Chromium and Firefox.

## Closed (2 December 2026)

`emacs-gtk | Emacs` follows Neovim in amy-categories' Tools row, with GNU Emacs's own 128-pixel icon
(`etc/images/icons/hicolor/128x128/apps/emacs.png` of the pinned 31.1 archive, GPL-3.0-or-later,
in the NOTICE and `demos/desktop/upstreams.json`); the desktop image does not install it.
`desktop-category-apps-browser.mjs` checks it: installed from its tile it opens in a window and
fullscreen, 5.9 s in Chromium and in Firefox (Neovim 2.7 s). Screenshots in
`work/evidence-2026-12-01/emacs-tile/`. Rebuilt: amy-categories, desktop (night/2026-12-01).

