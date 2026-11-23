# A session's clock is UTC: no time zone reaches it (owner: a or b)

- STATUS: OPEN
- PRIORITY: 110
- TAGS: page,owner,0.1.9

The X11 desktop's clock shows UTC (seen 2026-11-21, feature/x11-rice). The kernel sets every
process's environment itself (`kernel/dolly.c`: PATH, HOME, LANG, TERM; "The browser supplies none
of it"), and no image has a zone database.

Two ways, for the owner (asked 2026-11-22):
- **a.** A `tzdata` package (the zone database), and the user sets `TZ=Area/City` in the session. No
  interface change.
- **b.** The same package, and the page hands the kernel the browser's zone name at boot, which the
  kernel sets as TZ. No new host module, but the first value the kernel takes from the browser.

## Done when

The owner's choice is built: with it, `date` in a session and the desktop's clock show the chosen
or the browser's local time, in Chromium and Firefox.
