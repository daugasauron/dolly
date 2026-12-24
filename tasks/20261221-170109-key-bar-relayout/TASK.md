# key bar shrinks the frame under the first touch

- STATUS: CLOSED
- PRIORITY: 100
- TAGS: landing,phone

Found by the landing's stream A (22 December, about 02:00, feature/landing 99e70de06): on a phone,
the page's key bar (Esc, Tab, ...) appears after the first touch and shrinks the frame, so home lays
itself out again under the finger: the first tap or drag lands on a page that moves.

Wanted: the first touch does not move what is under it: the key bar's room taken from the start
(or only when a keyboard is wanted), measured on the phone emulation with the landing's tests.

Closed 25 December 2026, not done: the same thing as 20261224-022537-first-tap-on-a-phone, which has the measurements and the ways to do it.
