# The addresses of xfce.org do not resolve, so builds without its sources stop

- STATUS: OPEN
- PRIORITY: 50
- TAGS: build,sources,gtk

- 23 December, 14:54: `archive.xfce.org`, `docs.xfce.org` and `gitlab.xfce.org` give SERVFAIL; github.com, npm, ftp.gnu.org and
  download.gnome.org resolve. So it is on their side or at this resolver, not this PC's network. Two swarm builds stopped on it.
- Who meets it: anyone who builds an image with Mousepad or the desktop's Xfce parts and has no cached source. Finished images and npm
  packages are not affected. On this PC the sources are in `night-1201/.cache` and shared among the trees.
- Next: look again in a day. If it stays, give these rows a second address, as shared-mime-info got one
  (tasks/20261223-050700-shared-mime-info-archive-repacked).
