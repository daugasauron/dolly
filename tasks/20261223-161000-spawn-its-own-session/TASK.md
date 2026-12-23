# Claude Code's shell needs a child that leads its own session

- STATUS: OPEN
- PRIORITY: 50
- TAGS: core,kernel,libc,janis

- Claude Code runs `spawn(SHELL, ["-c", "-l", COMMAND], { detached: true, windowsHide: true })`. Janis refuses `detached`, and rightly: in
  Node it puts the child in its own session, while Dolly's kernel passes a fatal signal, Ctrl+C and a deadline down to every descendant.
  Accepting the option would promise a separation that does not exist. Read in the kernel's code; a probe of the signal case is queued.
- Needed: a spawn flag, "leads its own session", that the kernel, libc (`posix_spawn` with POSIX_SPAWN_SETSID, `setsid`) and then Janis respect.
  It rebuilds every image, so it goes with a core batch. Decide first what still ends such a child: closing its terminal, the deadline.
- Design and a test that needs no Claude Code: `work/swarm/index/agents.md`. `swarm/agents-claude-shell` stays unmerged.
- Seen in Chrome (agent 02, 23 December): ending a parent alone, with SIGTERM or SIGKILL, ended its child too, as read in the kernel.
- The `closed-source-agent` image has no `ps`, which Claude Code calls when it stops a command; from its code, stopping would fail there (not
  run). `Dollyfile-ps` goes in together with this.
