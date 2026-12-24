# shared-mime-info: the server repacks the archive, so a fresh checkout cannot fetch it

- STATUS: OPEN
- PRIORITY: 60
- TAGS: sources,0.1.12

gitlab.freedesktop.org now answers the pinned address of shared-mime-info 2.5.1 (`demos/gtk/source-pins.sh`) with bzip2 under the
`.tar.gz` name: 8,008,103 bytes, SHA-256 b75b420d…, where the pin is gzip, 8,873,027 bytes, ea248ea1…. The tar inside is the same
to the byte (473a3aad…), fetched once on 2026-12-23 at 05:07. The fetch refuses it, rightly.

- Reach: whoever builds GTK's images from source without a cached copy, v0.1.11 included. Images and npm packages already built hold
  what they need.
- The three other archives GitLab servers make on request (tree, Eigen, Xolonium) still match their pins.
- Found by swarm agent 03 while preparing `swarm/next-0.1.12`; this PC has the pinned file (`dist/static/gtk`).
- Every pinned address answered a request for its headers on 23 December, 05:57 (326 of 327 on 60 hosts; the last is ReactOS's
  base address, no file). That shows the files are there, not that their bytes match. v0.1.11 itself still names zsh 5.9.2 where
  zsh.org no longer keeps it; main has the new address (36d31198e).
- Remedy on `swarm/source-mime` (eacdfb254): Beyond Linux From Scratch's store at ftp.osuosl.org has the pinned bytes; only the address
  changes, so no recipe and no image. A checkout with an empty `.cache` fetched it there and the pin held.

Done when a checkout with an empty `.cache` fetches the file and its pin holds: an address whose bytes do not change (a file the
project attached to its release, or a distribution's source mirror), or our own copy beside the release.
