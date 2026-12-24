# In a window only the first finger exists, so a program with two loses one when it moves from the page to cher or the phone shell

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: audit,cher,phone,input,sdl2

## State
Found by reading, 24 December 2026, at main e65e5edec (code as 069e5a4c0). Not run. Nothing is changed. Still so on round/0.1.12.

## The finding
A window's POINTER record has room for every finger: `a` is the contact, `b` its pressure, PRIMARY marks the first (`host/aretha/aretha.h:62,77`). No
manager uses it for a second one:
- the phone shell drops any finger while one is down (`demos/cher/shell.mojo:263`, `:276`);
- cher does too (`demos/cher/cher.mojo:91`, `:108`), and makes the first a mouse press.
SDL's window half then hands the record to the mouse path (`SDL_dollyvideo.c:529-533`) and never makes an SDL finger of it, though on the page the same
driver reads touch@0 and gives real ones.

So a program with a stick under one thumb and a view under the other works alone on the page and not as a window, and the phone shell, whose whole
purpose is a phone, is where it fails. The owner's rule is one program for phone and PC. `fingers`, which is installed in `cher-phone`
(`Dollyfile-cher-phone`), must take the leases itself and so covers the shell. Noted in passing in task 20261222-113711-demo-swarm
("an application over cher gets no multi-touch") and as half a sentence of the parked SDL change in 20261215-135440; no open task.

## Ways to reconcile
1. Recommended: once the first finger belongs to a window (not to an edge, the bar or the keys' panel), each further finger goes to the same window
   with its own contact and without PRIMARY; a lifted or cancelled one is its RELEASE. SDL's window half makes SDL_SendTouch of a record whose
   contact is not 0. The contract does not change. Rebuilds cher and sdl2.
2. A second events file for touches: a second way for the same thing; no.

## Done when
`fingers` shows two contacts in a window under the phone shell, by the emulated touches its own test sends.

Closed 25 December 2026, not done: the same thing as 20261224-142706-one-finger-in-a-window, which now names the phone shell and SDL too.
