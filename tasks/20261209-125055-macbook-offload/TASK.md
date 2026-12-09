# Offload builds and tests to the build VM on the owner's MacBook

- STATUS: CLOSED
- PRIORITY: 280
- TAGS: build-vm,iteration,tests,0.1.11

## State (9 December 2026)

Open. The owner, 9 December: "now we have more compute on my macbook, I want you to set that up to
be able to offload to it."

The VM: `ssh dolly-vm` (Lima instance "dolly" on the MacBook, i9-9880H, 16 threads, 16 GiB; the VM
has 14 vCPU, 11 GiB, 199 GB free), Ubuntu 22.04, Chrome 156 as on uber, Node 22.23.4, systemd user
units with linger. No GPU: Chrome there renders in software, so GPU tests stay on uber. Wi-Fi only
(about 136 Mbit/s). It already holds the telemetry stack (k3s) and the archive of offloaded work trees.

Set up on 9 December (scripts in work/vm/, machine-specific like work/slot.sh):
- `work/vm/sync.sh TREE [COMMIT]`: pushes the commit to dolly-vm:~/dolly.git and checks it out in
  ~/dolly; rsyncs node_modules, Playwright's Firefox, build/'s runtime outputs (338 MB: no staged
  sources, logs or releases), dist/, the pages generate-routes.mjs wrote (ignored, so the checkout
  leaves them out) and uv's standalone Python 3.12 (the VM's is 3.10, without the tomllib that
  demos/rust's prepare-tokio.py imports). The first sync of round 10o's tree (b08125a3f) sent 63 GB
  in 1 h 48 min (9.8 MB/s, capped at 10m on the owner's Wi-Fi); a later one sends only what changed.
- `work/vm/run.sh NAME COMMAND...`: COMMAND in ~/dolly as the VM's user unit vm-NAME (MemoryMax 9G,
  so the telemetry stack keeps its share), its log back in work/vm/runs/NAME.log, its exit status
  returned.
- `work/vm/suites.sh TREE`: sync, then `scripts/round.sh suites suites` on the VM, its suites.log and
  (when it passed) suites.passed copied into TREE's build/round/, where `round.sh verdict` reads them;
  so uber runs `round.sh gpu gpu` at the same time.
- The VM needed zlib1g-dev (programs/commands/gzip.c's test compiles with the host's cc).

Measured: `npm run test:source` on the VM, 483 of 483 in about 2 minutes.

First suites run (14:48–16:02, 74 min against uber's 110): test:source passed; the rest failed on the
sync, not on Dolly. The route pages were missing (every page.goto a 404, test:artifacts' boot route),
so were dist/static/llm's weights (test:artifacts stats them), sysctl (npm-browser; the unit's PATH
lacked /usr/sbin) and tomllib. All four fixed in the scripts above; second run started 16:06. Left to
see there: host-compute-browser over its 120 s and image-input-browser over Chrome's storage quota.

Second run (sync 16:06–16:30 with the model's 14 GB, suites from 16:30): test:source 483 of 483 and
test:artifacts 29 of 29 pass. The core browser tests time out: at 17:30, 17 passed and 23 failed,
nearly all on their own deadlines ("core exceeded 120 seconds", "custom session exceeded 300
seconds"), at a load of 7.5 on 14 vCPUs, memory 7.9 of 9 GiB, no OOM. A Node loop (3e8 steps, 200 MB
touched) takes 5.6 s on uber and 9.6 s on the VM while the suite runs: a VM core is about 1.7 times
slower (the MacBook's i9-9880H, which throttles under load). A test that takes 80 s on uber beside
three others does not fit 120 s there.

## Done when

- One command on uber runs a test or an image build of a given commit on the VM and brings back its
  log and exit status; the VM's tree has the images that command needs.
- A suites run on the VM passes as on uber, with its time recorded here, so a round can run its
  suites there while uber runs the GPU stage.

## Closed, 9 December 2026

The second run ended at 17:50: the kernel killed the unit at its 9 GiB cap (`memory: usage
9437184kB, limit 9437184kB, failcnt 612925`, journalctl -k), after test/touch-browser.mjs. The
cgroup had been at its cap long before: the core suite's four tests side by side, each in two
browsers, need more than the VM's 11 GiB (uber has 60), and reclaim at the cap made tests that take
seconds on uber exceed their 120 s. With cores 1.7 times slower besides, the VM does not take a
round's browser suites: on it they would outlast uber's suites (about 49 minutes after tests-audit's
changes) rather than run beside uber's GPU stage.

What it takes: `work/vm/run.sh NAME COMMAND...` on a tree `work/vm/sync.sh` made, for source tests
(483 of 483 in about 2 minutes), test:artifacts (29 of 29), a single test's ten-run series and
image builds within 9 GiB. run.sh now also ends, with 137, when the VM's unit is gone without an
exit line (a kill), instead of polling forever. The MacBook slept at about 20:30; the owner set
`pmset -c sleep 0 disksleep 0 womp 1 tcpkeepalive 1` at 21:44, so on its charger it stays up.

Done-when: the first holds (run.sh, measured); the second, suites passing on the VM, does not fit
its memory: judged, not done.
