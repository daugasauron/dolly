# Donna: amy doesn't work in the native app, so installing anything fails

- STATUS: CLOSED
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

## Found and fixed (lane A, 14 December 2026; Donna branch fix/amy-packages, 17d9587)

Evidence: `work/evidence-2026-12-15/donna-amy/`.

- Cause, reproduced from a fresh unzip of the owner's zip, headless (`donna serve default`, `donna
  attach`): `amy list` and `amy install jq` ended 1 with no message. packages@0 named the session's
  image directory, the zip's `images/`, a `file:` URL, and amy takes an http or https server alone
  (amy.c `valid_server`, which fails without a word). And the zip's `amy-index.txt` was empty:
  release/linux.sh kept the index rows of the carried images, which are images, not packages.
- Fix, in Donna alone: packages@0 names a packages directory, `--packages URL`; else the image
  directory when it is served; else `https://slopshare.dev/vVERSION/`, the published site of the
  images' build. It is the person's choice, not judged, its packs verified and cached as a boot's.
  The zip carries no index; its README says where packages come from. A package of another build
  is refused (`amy server https://slopshare.dev/v0.1.10/` then `amy install xxd`: I/O error, the
  image build ID differs), so a release's zips must be built from the release's own dist.
- Fullscreen is Ctrl+Alt+Shift+F, F11 no longer: a unit test checks that no chord takes Escape, F11,
  Ctrl+Alt+F1 to F12 or Super. On the desktop image the chord is Donna's window's, so IceWM's own
  Ctrl+Alt+Shift+F (a window fullscreen inside the desktop) no longer reaches it there.
- Donna's suite (`env -u DISPLAY DOLLY=work/night-1201 cargo test --release`): 138 passed, 0 failed,
  5 ignored; the new CLI test (images on disk, packages over HTTP, `amy install jq`) and unit tests
  10 of 10 (`suite.log`, `new-tests-10x.log`).
- Zips of 17d9587 on round 11n's images (`zips.log`): donna-0.1.11-x86_64-linux-gnu-x11.zip
  4825b3ea…, -wayland.zip b49ded88…, in work/lanea-donna/target/release-zip/. From fresh unzips with
  `--packages` naming round 11n's directory served on 127.0.0.1: `amy install jq less tree` in both
  builds headless; in the X11 build's window on Xvfb, `amy install jq` typed at the command line
  (`window-3.png`), and on the desktop amy-gui listing 280 packages and installing Lantern Drift
  (`desktop-2.png`, `desktop-3.png`). Without `--packages` amy says the published site has no
  index until 0.1.11 is published (`default-unpublished.log`). No Wayland compositor here: the
  Wayland window is untested.

## Closed (18 December 2026, 18:59)

Not done: Donna is not a focus (the owner, 3 December).
