# Wine test: timing races beside busy loops (8 of 10 with 12 loops)

- STATUS: CLOSED
- PRIORITY: 340
- TAGS: bug,flaky,test,wine,0.1.11

## Closed, 15 December 2026

Demo-only: the owner, 14 December, Wine "is just a demo thing" and "no one will ever use wine in
dolly". The Wine test passes at a round's own load (11l to 11n); its races beside busy loops are not
worth more work. fix/wine-load-races (two races fixed, 9 of 10 loaded) stays unmerged.

## State

From tasks/20261211-053437-round-11d-failures (closed 13 December, round 11m passed): wine-browser
on round 11k's images with 2b576ab12 (every Start menu key waits for the menu) passed 8 of 10 runs
beside 12 busy loops (work/evidence-2026-12-12/fixes-11k-ten/summary.txt, wine-d*.log). At a round's
own load it passed in 11l and 11m. The races left:
- Run 9: Notepad's taskbar button, clicked after WineMine's drag, never made Notepad active within
  60 s (WineMine active, its own taskbar button listed).
- Run 8: GIMP's second start came before the first GIMP had exited: Wine's "It is running: ... a
  program runs once at a time" (build/wine-evidence/failure-gimp.png in work/night-1201 then).
- Fixed 700 ms waits remain for the programs' own menus: the desktop's right-click menu, NetSurf's
  and Notepad's Edit menus.
- Open question: a program opened from a desktop shortcut (wine_dolly_open_file) and still open when
  the desktop shuts down left the shell's prompt wait unmet (1d71aaa32's ten runs, all failed); a
  menu item's program (wine_dolly_start_program) does not. Does it outlive the desktop?

## Done when

Each step waits for what it needs, and wine-browser passes ten times alone and ten beside 12 busy
loops per run (both browsers each run); the shortcut question answered, fixed in the desktop if it is
a defect there.

## Closed, 15 December 2026

Not done: demo only; the Wine test passes at a round's own load (rounds 11l to 11n);
fix/wine-load-races (alone 10 of 10) left unmerged. If the Wine test fails a round again, make it
opt-in rather than spend more on it.
