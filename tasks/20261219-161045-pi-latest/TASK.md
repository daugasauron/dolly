# Pi at its latest version (1.10.0), in the batch round

- STATUS: OPEN
- PRIORITY: 960
- TAGS: pi,upstreams,owner,0.1.11

## The owner (19 December 2026, about 16:00)

"Whats the current version of pi in this new system? I want to upgrade to the latest version, this
is important."

## State (16:10)

Pi was 1.8.0 (npm, 3 December). npm's latest is 1.10.0 (11 December; 1.9.0 and 1.9.1 between).
fix/pi-1.10 (5fb353c7d, work/pi-110, from round/20): pi-coding-agent, pi-agent-core and pi-ai at
1.10.0 in package.json, and the lock moves only Pi's eight packages (pi-codemode, pi-mcp,
pi-schema, pi-telemetry and pi-tui too); Dollyfile-pi installs 1.10.0. Its changelog's one breaking
change is codemode's tools that an extension registers late (Dolly's extension registers its tools
at load); 1.10.0 imports the same 36 Node built-ins as 1.8.0, so Janis should need nothing new.

Next: merged into round/20 with binaryen's fix once the images stage ends (no recipe change under a
running build), its images built in the stage's second pass, then Pi's tests 10x with the batch's
(pi-browser, tools.artifacts, local-llm, pi-agent's and the personas'), then the round's verdict.
