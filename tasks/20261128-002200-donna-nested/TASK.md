# Donna inside Dolly: Wine takes no clicks or keys, the X11 desktop stays black

- STATUS: OPEN
- PRIORITY: 160
- TAGS: bug,donna,desktop,wine,owner,0.1.9

The owner (2026-11-28, 00:00), on Donna's tile in the desktop served on 9069 (main `9325cc926`):
"I tried wine and the clicks just didn't work, and the x11 desktop was just black." On 27 November I
reported that the nested sessions took up to 8 minutes to appear. That was wrong: it came from
screenshots taken two minutes apart, and I never tested a click inside them.

The owner wants Wine and X11 inside Donna inside the desktop to work, and Dolly inside Ladybird
inside Dolly (`20261125-092706-dolly-in-ladybird`): both bonuses beside the release candidate.

## Measured (28 November, `work/desktop-serve6/build/probe/`, Chromium, display :155)

- `donna-click.mjs`: `donna run wine` in Ghostty. Wine's desktop showed in 36 s, and its clock kept
  time. Clicks on Start opened no menu in 180 s, and Ctrl+Escape opened none either. Donna's log
  holds only GTK's `g_module_symbol` criticals.
- Natively (Donna `f4f9249`, Xvfb :153, the same catalog), one click on Start opened the menu within 10 s.
- `donna-speed.mjs`: keys reach the nested command line (`donna run default`); a command ran there.
- `donna run desktop` (27 November screenshots): IceWM's taskbar draws and its clock ticks, but the
  wallpaper (PCManFM's desktop) and Ghostty never come, still not after 10 minutes. The desktop is
  Xsdl's 1600x900, scaled into Donna's window.

Inside Dolly, Donna interprets with Pulley, and a process's memory is at most 2,048 pages
(`PROCESS_PAGES_INSIDE_DOLLY`, 128 MiB), allocated whole. Wine's driver (`winedolly.drv`) and Xsdl
read input@0; the nested command line takes its keys through the terminal.

## Done when

Inside Donna inside the desktop, Wine's Start menu opens at a click and the X11 desktop shows its
wallpaper and Ghostty, measured in Chromium and Firefox.
