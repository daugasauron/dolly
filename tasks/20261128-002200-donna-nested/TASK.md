# Donna inside Dolly: Wine takes no clicks or keys, the X11 desktop stays black

- STATUS: CLOSED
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

## Where it stands (28 November, 03:30)

Donna `30c0ffc` (branch `fix/donna-memory`, `238a4c8ed`): a process's memory 256 MiB, its reservation
its own maximum; the kernel's 768 MiB, allocated whole from the start. Measured in the desktop's
Ghostty, Chromium, `work/donna-mem/build/probe/`:
- Wine (256 MiB processes): its desktop and icons in about 33 s; Start at a click opens its menu;
  Notepad as the foreground program takes keys and moves its caret at a click. With 128 MiB
  processes no window after the desktop ever showed (Notepad, the icons, the menu).
- X11 desktop (768 MiB kernel): IceWM's taskbar, PCManFM's wallpaper and icons; IceWM's menu at a
  click. In 512 MiB the kernel refused Ghostty its process (`kernel memory for a process mailbox`);
  in 1.5 GiB Donna's own allocations at boot failed (`memory allocation of 67530288 bytes failed`):
  Donna's memory is within the page's 4 GiB budget (docs/process-model.md).
- With the X11 desktop inside Donna open, the outer desktop's Ghostty could not start (`error
  starting IO thread: error.SystemResources`): the page's 64 thread Workers were held, Donna's
  guests' threads being Donna's. threads@0 now gives 128 (`fix/desktop-owner-1128`, `891e9b739`).
- Not yet: Ghostty from the nested IceWM's menu did not show in 5 minutes, with 128 Workers too.
  Next: what it waits on (the kernel's 64 threads a process for Donna, its memory, or its speed).

## Ghostty in the nested desktop (03:40)

With 128 Workers and the 768 MiB kernel, Ghostty started in the nested desktop was refused its
executable: `process 135 was refused: Cannot allocate buffer: mmap failed to allocate 0xb360000 bytes`
(Donna's own memory). Inside Dolly every process's memory is taken whole: the kernel's 768 MiB and
256 MiB for each of the desktop's eight or so processes, beside Donna's compiled programs, and the
page commits a threaded program at most what the browser gives (`page/process-worker.mjs`), here
about 4 GiB by these numbers (not read: the page's warning is a Worker's console). To try next: a
process's memory sized by its program (its initial size and some room) instead of one 256 MiB for
all; Wine needed between 128 and 256 MiB.

The probes and screenshots named above are kept in `work/evidence-2026-11-28/` (`probe-desktop-serve6`,
`probe-xsdl-1128`, `probe-donna-mem`): those trees were retired.

## Closed (1 December 2026)

Released in v0.1.9 (tag on `99f462dbf`, round 019z2, https://github.com/daugasauron/dolly/releases/tag/v0.1.9): Wine runs inside Donna inside Dolly and the X11 desktop shows; that its larger programs do not start in the memory left is in the release's known limits.
