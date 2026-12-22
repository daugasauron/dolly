# touch@0's lease does not pass to a program over cher, as display's and input's do

- STATUS: CLOSED
- PRIORITY: 600
- TAGS: core,touch,cher,phone,0.1.12

## Finding (Fable, building the live landing page, 21 December 2026)

When cher (the window manager) holds the page and a program runs over it, display@0's and input@0's
leases pass to the program (kernel lease stacks, host/input/kernel.c's release_lease and its
resumed focus), but touch@0's does not. So the landing's cher takes no fingers ("fingers off"): a
tap is a click, and an application over cher gets no multi-touch. Details in the landing's task log
(tasks/20261221-184449-site-launches-cher on feature/landing).

## Fix

touch@0's kernel side leases as input@0's does (a stack, the reading lease the top one, a release
resuming the one below). It is a host module's kernel side, so the first core round's batch, after
poll-ready-count.

## Done when

A program over cher reads fingers while cher holds its own lease below; cher's touch tests and the
phone shell pass; the landing's cher takes fingers again.

Closed 22 December: in main and in 0.1.11; its tests passed 10 times alone and in the final round
(ca6ac9516: suites 173, gpu 50).
