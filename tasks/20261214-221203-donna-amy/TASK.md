# Donna: amy doesn't work in the native app, so installing anything fails

- STATUS: OPEN
- PRIORITY: 430
- TAGS: bug,donna,packages,0.1.11

## The owner (14 December 2026)

"I launched donna and it looks really nice but the problem is that amy doesn't work so it's kind of
pointless."

## Known

Donna's Linux zips (~/dev/donna/target/release-zip/donna-0.1.11-x86_64-linux-gnu-{x11,wayland}.zip,
installed for the owner at ~/.local/opt/donna-0.1.11-x86_64-linux-gnu-x11, `donna run`) carry only the
default, desktop and wine images and a catalog of those three. amy installs from the image directory's
package index through packages@0, so with no packages beside the binary it has nothing to install;
whether that is the whole failure is not measured. Donna's code is in ~/dev/donna (its own repo and
tasks); its main is 552a10f.

## Next

Reproduce exactly what the owner sees (`donna run`, then `amy install` of a package, and amy-gui on the
desktop), find the cause, and make amy work from the zip: packages fetched from a Dolly site Donna
names (the published one by default, or a local image directory), verified as the page verifies them,
cached on disk; and say in the README where packages come from. Tests in Donna's suite; a new zip.

## Done when

From a fresh unzip, `amy install` of a common package and an install from amy-gui on the desktop work,
offline packages excepted, in both the X11 and Wayland builds.
