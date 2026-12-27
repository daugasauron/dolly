# phone-shell passes no mouse on

- STATUS: OPEN
- PRIORITY: 150
- TAGS: demos,cher

## State, 26 December 2026

Found, not begun.

## Finding

`demos/cher/phone-shell.mojo` gives the records of input@0 to `Shell.key` alone, so a window under it gets fingers and keys but
no mouse. A page that runs `phone-shell` (`cher-phone`) in a narrow window of a PC doesn't answer to a click or a wheel.

Seen on 26 December with mariah under both managers in one build, Chrome at 1600x900: under `solo` a click set the cursor and Save
saved; under `phone-shell` neither arrived, whether the button was held for 0 or 80 ms.

Mending it rebuilds `cher-build` and every image on it, so it waits for a round with other changes there. Done when a mouse
clicks and scrolls in a window under `phone-shell`, with a test.
