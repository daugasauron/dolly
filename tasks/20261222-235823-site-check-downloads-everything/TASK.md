# The release's site check downloads the whole site, and the PC crashed twice during it

- STATUS: CLOSED
- PRIORITY: 100
- TAGS: release,tools,0.1.12

- 22 December 2026: the PC went down at 23:40:44 and at 23:53:09, both times while `published-version.mjs verify` fetched
  v0.1.11's 18 GB from slopshare.dev over Wi-Fi at 85 Mbit/s. /tmp was wiped each time and every running job lost.
- First crash, from the kernel log: the Wi-Fi driver. `rtw89_pci_release_tx` read entry 27904 of a table of 512, then
  a NULL pointer (rtw89_8852be, kernel 6.8.0-149). The three power options known to help were already set in
  /etc/modprobe.d/rtw89.conf. Second crash: a record exists, /var/lib/systemd/pstore/179795118/dmesg.txt, readable only by
  root; that it is the same fault is likely, not shown.
- A minute before the second crash a swarm agent also fetched Firefox, 311 MB in 20 seconds (about 125 Mbit/s).
- The owner: "That sounds like a stupid test. I DO NOT want my PC to crash again, don't do stuff like that but record the
  problem." The check was stopped and is not to be run again; no large downloads from this PC.
- What it adds is little: the upload tool already sends each file by its hash, and the site serves the tested list.
- Fix: `verify` compares the served `deployment.sha256`, then a small part (the pages, scripts and headers, and a few
  large files' sizes by HEAD), within a fixed limit of about 100 MB. docs/development.md's step and publish scripts follow.
- For the PC: a network cable avoids this driver; a newer kernel may hold a fix.

## v0.1.11 without that check

- Boots in Chromium and Firefox on slopshare.dev and daugasauron.com, v0.1.10 and v0.1.11 (all eight passed before the crash).
- The served `deployment.sha256` equals the tested one; 151 of 7,385 files were compared, all equal; none differed in
  the earlier, cut-off runs either.

Closed, 27 December 2026. In the release: `published-version.mjs check` receives 16 MiB at most; `verify` is gone.
