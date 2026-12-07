# cyndi's console: Pi's bash fails ("Dolly does not support detached processes"), copy, paste and the cursor

- STATUS: OPEN
- PRIORITY: 240
- TAGS: cyndi,pi,0.1.11

The owner, 7 December 2026, on round 10 of 0.1.10 (9076, work/serve-main10, cyndi-sales): the console is
"not working well, copy paste, cursor location bugs, and most importantly pi doesn't work well": every
bash call ends "Error: Bash command failed: Dolly does not support detached processes".

- That error is janis's (demos/javascript/janis.js, childOptions) for a spawn with `detached`: Pi's upstream
  bash tool. Dolly's Pi replaces it with demos/pi/dolly-tools.js, which pi-dolly installs as
  /home/dolly/.pi/agent/extensions/dolly-tools.js, so in the owner's console Pi ran without that extension.
  cyndi-browser.mjs's Pi test passes because it installs Pi another way (installProbe("cyndi", "pi-dolly") on
  system); reproduce the owner's path: cyndi-sales, the console, `amy install pi-dolly`, `pi`, and make the
  test follow it.
- Copy: the console has Ctrl+Shift+V paste (0483a38f2) and, likely, no copy of its text out.
- The cursor's position: to reproduce (at the prompt, and in Pi's TUI).

Done when, in cyndi-sales on both browsers, Pi installed from the console runs a bash command and drives the
notebook, text copies out of and pastes into the console, and the cursor sits where the next character goes.

7 December, 22:08: in the analyst persona (demos/personas/analyst, Pi from its recipe, round 10's packages) Pi's
bash runs in cyndi's console and drives the notebook: the failure is particular to `amy install pi-dolly` at
run time in cyndi-sales (where dolly-tools.js lands, or whether Pi started then reads it).
