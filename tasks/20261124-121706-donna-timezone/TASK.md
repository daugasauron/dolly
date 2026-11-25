# Donna has no timezone@0, so default cannot declare it yet

- STATUS: OPEN
- PRIORITY: 100
- TAGS: donna,host-modules,0.1.9

`timezone@0` (`host/timezone/`, feature/timezone) gives an image that declares it the browser's
zone as `TZ`. It first had `default` declare it, and round 019c's Donna test then failed: Donna
(the native host, ~/dev/donna) refuses an image that needs a module it lacks, and `donna run
default` is what the test does inside the X11 desktop. So `default` does not declare it for now
(feature/timezone `9c974ec32`); the desktop images do.

## Done when

Donna provides `timezone@0` from the operating system's zone (the same contract: the name written
at `dolly_timezone_name_address()`, then `dolly_timezone_set`), `default` declares the module and
installs `tzdata` again, and the Donna and time zone tests pass in Chromium and Firefox.
