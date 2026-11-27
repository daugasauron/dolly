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

## Cause found for the black desktop (28 November, 00:30)

`donna run desktop -- /bin/slop -c '…'` with PCManFM's and IceWM's errors in files: PCManFM's
process failed with `mmap failed to reserve 0x20000000 bytes: Out of memory (os error 48)`. wasmtime
takes the engine's reservation for every memory whose maximum fits in it, and Donna's was the
kernel's 512 MiB, so each process took 512 MiB, whatever its own maximum (128 MiB). Donna `69285d2`
makes the reservation a process's maximum and starts the kernel's memory at its own maximum, which a
shared memory holds from the start anyway (`work/donna-mem`, branch `fix/donna-memory`).

With it, the nested desktop shows IceWM's taskbar and PCManFM's wallpaper within 2 minutes. Ghostty
is not started by the desktop (the outer desktop's probes open it with Ctrl+Alt+Enter, which the
outer IceWM takes first). A click on the nested taskbar's Ghostty launcher opened nothing in
4 minutes, and PCManFM's desktop icons do not show.

## Wine (28 November, 01:00-01:30)

Wine's desktop shows in about 31 s, but no window after it: Notepad as the wine image's foreground
program (`donna run wine -- /bin/foreground -i /usr/bin/wine notepad`) never showed in 4 minutes,
while native Donna shows it within 5 s. Its errors are those of every run (wineboot not supported,
WINSPOOL's Printers key); no process failed. The page warned of no process memory below its maximum
(Donna's is 131,072 pages). Next: a process's maximum of 256 MiB (Donna `54157c8`), to tell whether
Notepad stops at its 128 MiB.
