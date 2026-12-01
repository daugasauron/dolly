# Emacs in amy's application list on the desktop, with an icon next to Neovim

- STATUS: OPEN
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
