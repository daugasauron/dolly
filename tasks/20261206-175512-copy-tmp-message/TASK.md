# dollyfile: a COPY into /tmp fails as "artifact X: Invalid argument"

- STATUS: CLOSED
- PRIORITY: 60
- TAGS: dollyfile

Round 9 (6 December 2026) failed cyndi on `COPY /Dollyfile-ghostty-build … /tmp/cyndi/ghostty/…`:
`dollyfile: artifact /Dollyfile-ghostty-build: Invalid argument`. The engine refuses a COPY destination
an image does not keep (`dolly_fs_unretained_path`, programs/dollyfile.c, in load_artifact) with -EINVAL,
and the message names the artifact, which reads as a broken snapshot: an hour went to checking the
snapshot, the input reads and the receipt before the destination.

Fix: refuse before reading the artifact, naming the row's destination and the rule (a COPY lands where
the image keeps files, never in /tmp). It changes the engine and so the seed: after 0.1.10's release.
cyndi now copies to /usr/lib/cyndi/ghostty (b10c6138e).

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 6 December. A clearer message that changes the seed; not taken up.
