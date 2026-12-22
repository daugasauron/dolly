# A thread's start that is refused half way keeps its Worker's slot

- STATUS: OPEN
- PRIORITY: 80
- TAGS: page,threads,0.1.12

Found by Codex (22 December, on 27b9d7117; launch-mailbox.patch here, sha256 13ab96c1). Between
threads@0 giving a Worker and thread.worker being set, a refused mailbox allocation or registration ends
the Worker without telling the provider, which keeps counting its slot; a control buffer that cannot be
allocated leaves the Worker alive as well. 18 simulated failures kept 18 slots and six Workers in
Chromium and Firefox; with the patch none. Its Node test fails 2 of 4 on the old code and passes 4 of 4 ten
times with it.

Triage: the next maintenance batch. It takes an allocation refused at that moment, never seen by
itself. Donna's counterpart: Codex looks at it.

Donna (Codex, 22 December): the same on a refused OS thread, 1 MiB of kernel memory each; fixed on
fix/display-terminal (a97af38), beside ea023c7 and 2a166e4, for Donna's next zips. Built and tested by Codex, not here.
