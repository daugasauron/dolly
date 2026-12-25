# The house's archive of Dolly's sources is made of the version that ships it

- STATUS: OPEN
- PRIORITY: 110
- TAGS: demos,shakira,release

## State

Found while the demos of the next version were made, on or after 24 December 2026.

## The finding

From R3, 26 December, for the version after 0.1.12. Whose: demos/sweep and demos/shakira (01).

`demos/sweep/prepare-sources.sh` makes `agents-repo`'s archive of the fixed commit edf841846 (23 December). In 0.1.12 it goes in
as it is, on the coordinator's word.

Needed:

1. The archive holds the sources of the version it is published with.
2. It leaves out `demos/deep-hedger/paused-2026-11-24`: its 25 files with `/home/daug` in them are in the published main, and no
   longer in 0.1.12's sources.

To solve with it: `demos/sweep/agents.acts` begins from the files as they were on 24 December, so a newer archive and this log no
longer fit together. Either the log is recorded anew, or the city plays it on the files it names itself.

Done when: the archive's list of files is that of the version's commit without what `prepare-sources.sh` names; the search for
`/home/daug` finds nothing in it; the house's city and its editor (`kernel/pty.c`) work in Chrome and Firefox.
