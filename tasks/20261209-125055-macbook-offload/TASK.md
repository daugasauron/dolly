# Offload builds and tests to the build VM on the owner's MacBook

- STATUS: OPEN
- PRIORITY: 280
- TAGS: build-vm,iteration,tests,0.1.11

## State (9 December 2026)

Open. The owner, 9 December: "now we have more compute on my macbook, I want you to set that up to
be able to offload to it."

The VM: `ssh dolly-vm` (Lima instance "dolly" on the MacBook, i9-9880H, 16 threads, 16 GiB; the VM
has 14 vCPU, 11 GiB, 199 GB free), Ubuntu 22.04, Chrome 156 as on uber, Node 22.23.4, systemd user
units with linger. No GPU: Chrome there renders in software, so GPU tests stay on uber. Wi-Fi only
(about 136 Mbit/s). It already holds the telemetry stack (k3s) and the archive of offloaded work trees.

## Done when

- One command on uber runs a test or an image build of a given commit on the VM and brings back its
  log and exit status; the VM's tree has the images that command needs.
- A suites run on the VM passes as on uber, with its time recorded here, so a round can run its
  suites there while uber runs the GPU stage.
