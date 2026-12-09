# Site: a userspace to choose, and fewer applications to keep

- STATUS: CLOSED
- PRIORITY: 190
- TAGS: site,owner

The owner (2026-11-28, 16:20): the top of the site offers a "userspace" to choose: command line
(default), X11 (the desktop) and Wine, better named; then the images as now, without blender-ui,
classicube, gnu-emacs, godot-airtime, godot-lantern-drift, mojo-gpu, neovim, pi-phone,
python-data, tmux-panes and x11-desktop. amy is the installer, so fewer demos need keeping;
their packages stay.

## Done (feature/userspace-site 359aed8ee, merged into integrate/0.1.9j)

- `menu.html`: Userspace, three cards: Command line (default, marked as the one to start
  with), Desktop, Windows programs (Wine). `test/site-browser.mjs` checks their order and routes.
- Ten application recipes deleted; `python-data` left the site's list but stays: it is one of the
  three npm images (`config/npm-images.txt`), and `test/npm-browser.mjs` builds a project on it.
- Tests: deleted where only the removed image was tested or the desktop's tests cover the same
  (x11, x11-clipboard, donna, ghostty-gtk, godot-x11, gtk-apps, photocraft-x11, godot-airtime,
  godot-projects, classicube); Emacs, Neovim and Mojo now run installed into default; tmux, speech,
  GTK, GTK 4, Qt and the time zone test keep their default/desktop parts. pi-phone's Pi menu and
  extension are gone with it.

## Open

- python-data as an npm image: keep, or remove it there too (the npm test's data project moves
  to another image then).
- Verified in round 019r, both browsers.

## State, 1 December 2026

The chooser is in v0.1.9. Left: the owner's answer on python-data as an npm image.

## Closed, 9 December 2026

The chooser shipped in v0.1.9. The one open point, the owner's answer on python-data as an npm image,
was not needed since; it is dropped with this task.
