# A session's clock is UTC: no time zone reaches it (owner: a new host module)

- STATUS: OPEN
- PRIORITY: 110
- TAGS: page,host-modules,0.1.9

The X11 desktop's clock shows UTC (seen 2026-11-21, feature/x11-rice). The kernel sets every
process's environment itself (`kernel/dolly.c`: PATH, HOME, LANG, TERM; "The browser supplies none
of it"), and no image has a zone database.

## The owner's decision (2026-11-24)

Asked 2026-11-22 between a `tzdata` package with `TZ` set by hand (a) and the page handing the
kernel the browser's zone name (b), the owner answered "This is a new host module?" (2026-11-23)
and then "I already answered this, time zone is a new host module" (2026-11-24).

So: a versioned host module, in its own directory with its `module.json` like the others, that
an image declares to receive the browser's time zone; a `tzdata` package for the rules; no zone
reaches an image that does not declare the module. The authority it adds (the browser's zone
name, readable by the guest) goes into `docs/browser-boundary.md`.

## Done when

With the module declared, `date` in a session and the X11 desktop's clock show the browser's
local time in Chromium and Firefox; without it, UTC as now. The capability allowlist tests
name the module.
