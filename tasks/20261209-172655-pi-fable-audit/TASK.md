# Fable in Pi audits Dolly from the inside: what an agent misses, in the terminal and on the desktop

- STATUS: OPEN
- PRIORITY: 295
- TAGS: pi,agents,audit,0.1.11

## State (9 December 2026)

Open. The owner, 9 December, after funding a new Anthropic API key (`~/.claude-api`, checked
17:25: claude-fable-5-2 answers from a page origin): "I want you to use fable in pi from within the
environment to audit it. Are there anything missing? Skills/useful extensions/shell syntax etc. The
goal is that it's easy for any agent to understand whats possible and to utilize it fully. Then
download the audit document from within dolly and fix the audit points (if relevant). It's
important that the agent inside the environment realized the power of it, it shouldn't just scratch
the surface." Then: "Do this in the terminal and on the desktop."

Two runs, each Pi with claude-fable-5-2 started by `pi-key ANTHROPIC_API_KEY` (the key never shown,
logged or kept in a snapshot):
- the terminal: pi-agent (Pi with `pi-dolly`'s prompt, skill, tools and theme);
- the desktop: Pi on the X desktop (pi-desktop: it sees the screen and works the pointer and keys).

Each writes its audit as a file in Dolly and hands it out with Pi's `download` tool (download@0);
the downloaded files are kept under `work/evidence-2026-12-09/pi-fable-audit/`.

## Done when

- Both audits downloaded from inside Dolly, with what each Pi tried, what worked, and what an agent
  lacks (skills, extensions, shell syntax, commands, docs, discoverability).
- Each point judged here: fixed (commit, measured in Pi again), or not relevant (why).
- A Fable run after the fixes finds the fixed points fixed.
