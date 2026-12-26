# cyndi: a second Stop within about a second and a half of opening ends Python

- STATUS: CLOSED
- PRIORITY: 100
- TAGS: cyndi,demos,parked

## The finding

- **What happens.** In cyndi-sales, two Stops more than a second apart while Python still starts: the second goes out as SIGINT, and
  Python, which has no handler yet, ends. Both cells say "ended with Python"; the next run starts another Python and works.
  Three of three plays in Chrome on 0222f6b83's image (26 December 2026, 05:27 to 05:30).
- **Cause.** The window sends the signal only once Python said that it is up, by its first `loading` message (0222f6b83). `record.py`
  kept that message with the last run, so a file that opens with one says "up" by itself, before its own Python is. A file without
  a kept run is not affected.
- **Mend.** `record.py` leaves `loading` messages out of the kept run. Natively, on a file with a kept run and a Python made 6 s
  slower: Python ends before the mend; after it both cells say "stopped" and the next cell gives its value.
- **Not covered by the tests.** `cyndi-browser.mjs` presses Stop twice in the `cyndi` image, whose file has no kept run.

## Done when

- The images are built with it, and two Stops at cyndi-sales's start leave Python alive in Chrome and Firefox, as a step of
  `cyndi-browser.mjs`'s part for cyndi-sales.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
