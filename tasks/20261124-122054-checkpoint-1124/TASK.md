# Overnight checkpoint 2026-11-24: round 019d on integrate/0.1.9, and the three agents running until 07:00

- STATUS: CLOSED
- PRIORITY: 190
- TAGS: checkpoint,0.1.9

The owner (2026-11-24 evening): fewer agents, an overnight checkpoint, the deep hedger paused at a
stable point, three agents overnight until 07:00, "wrap up the current tasks in the checkpoint
first though and document in tatr".

## State (2026-11-24, 21:20 JST)

**Round 019d** runs in `work/integrate-018` on `integrate/0.1.9` `da97f3d40` (unit
`dolly-round-019d`, log `build/round-019d.log`, stages from seed to gpu). Round 019b's second
pass made the new seeds a fixed point (compiler stage passed). What 019d adds to main:

| Work | Branch, commit | Task |
|---|---|---|
| Seed fixes batch 2 (fstatat, cc -Wl placement, tar end blocks, sigaction, a passwd entry) | `fix/seed-0.1.9` (round 019b) | seed tasks, close with the round |
| X11 desktop: speed (Ghostty 64 → 32 ms a key, amy-gui hover, IceWM's idle clock), SDL with both drivers and the keymap trap fixed, the owner's four requests (open on double click, menu hover, title buttons, keys the browser hands over) | `feature/x11-rice` `6a4e61f39` | `20261121-050403-x11-rice`, `20261123-225436-desktop-owner-1124`, `20261123-191930-sdl-x11-keymap-trap` |
| GTK 3 programs straight on the page (a `dolly` GDK backend), Mousepad both ways | `feature/gdk-dolly` `715443db4` | `20261123-132145-gtk-standalone` (closed on the branch) |
| `timezone@0` and `tzdata`; the desktop images declare it, `default` does not yet | `feature/timezone` `9c974ec32` | `20261123-132255-timezone`, `20261124-121706-donna-timezone` |
| A WebAssembly object in Janis (WAMR's fast interpreter): Rollup runs | `feature/janis-wasm` `a2a10024f` | `20261123-224208-janis-wasm` (closed), `20261123-232006-tail-call` |
| The deep hedger's findings: other names' data, question 2 on twelve histories | `feature/dh-ui` `fd26c76f7` | `20261121-050345-dh-41`, `20261123-132255-dh-owner-questions` |
| The desktop test's X11 filter checked with "libdolly" (donna names its libraries) | `624b74b66` | |

**Paused at a clean point:** the deep hedger (its agent stops after committing; 9060 keeps serving
frozen-12; one-off timers `dolly-dh-yahoo-fetch-0030` and `-0300` only fetch chains into
`work/dh-ui/build/dh-ui-evidence/yahoo/`), the GDK backend (left: two measured changes, the other
GTK 3 programs alone, GTK 4; in its task), the X11 desktop (done), Chromium's drawing side
(handed to the main line, `port/chromium-gfx` `aa53516df`).

**Running until 07:00** (Opus 5.5), each on its own branch, not in this round. The owner, 22:45:
"Ladybird is now the highest focus!" Ladybird runs at normal priority and gets the slots first;
the Chromium agents run under `nice -n 10`.
- Ladybird (`port/ladybird`, `work/ladybird`): the highest focus. LibJS's `js` runs in Dolly at
  QuickJS's speed; next a binaryen pass that spills pointer locals for conservative collectors (a
  shared tool), LibWeb, the RequestServer on the HTTP broker, a page rendered.
- Chromium main line (`port/chromium`): base and net rebuilt with PartitionAlloc's port, base's
  paths, `use_ozone`, `use_aura`, DCHECKs off; then `chromium-ui` and the window; then Crubit.
- GTK 4's `dolly` GDK backend (`feature/gdk4-dolly`, `work/gdk4`, from `feature/gdk-dolly`), so
  Ladybird's GTK 4 front end runs straight on the page as well as on X. It took the Blink agent's
  place at 23:00. Done at 02:30 (`95f3c2ff0`): a GTK 4 and libadwaita check program runs alone and
  on X in Chromium and Firefox, about one frame either way; Ghostty's and Donna's images (6 and
  7.5 GB peaks) are left for the integration round. Blink and V8 (`port/chromium-blink` `64b0f561d`: the V8 stage, merged with base
  and net `a0fc0fc8b`) stop at a committed point, and their V8 session goes on niced. The stage
  chain is base → net → ui → v8 → platform → blink. ANGLE and Qt 6 wait: Ladybird links Mesa's
  EGL, since WebGL is off upstream on Dolly.

Served for the owner: 9061 the X11 desktop (`work/rice`), 9062 the desktop with `timezone@0`
(`work/timezone`), 9064 GTK straight on the page (`work/gdk`, `amy install mousepad`), 9060 the
deep hedger.

## State (2026-11-25, 03:50)

Round 019d passed on `9f9653aec` at 03:37: every stage on the first run but the GPU stage, where
`godot-projects` timed out once in Firefox waiting for the GPU (180 s, the machine at load 15).
It passed alone on `:148`, and the GPU stage passed again in 81 minutes. Merged into main at
`f905fd570`, `feature/dh-ui` at `a4072e58f`, tag `checkpoint-2026-11-25`. Closed with it: seed-019,
cc-whole-archive, tar-end-blocks, sdl-x11-keymap-trap, timezone, desktop-owner-1124.
statx-automount and sigaction-nocldstop keep the `gtk3` wrapper's removal.

Overnight, Ladybird (`port/ladybird` `d981e4157`, agent stopped 06:32):
- The `ladybird` package draws a page fetched through the broker. `ladybird-browser.mjs` passes in
  Chromium and Firefox, with a collection at every allocation.
- Its GTK 4 window runs on the page (`GDK_BACKEND=dolly ladybird URL`), checked by hand in both
  browsers.
- It needed `threads@0` to lose its 32-a-process share; one limit of 64 Workers in the page
  remains (`8112ae063`, the integrator's decision). The browser peaks at 35.
- Octane: about 810-857 against `d8 --jitless` 5-11. Package 235 MB.
- Served on 9065 (`dolly-serve-ladybird`, `work/ladybird`).

Chromium's Ozone window on Dolly draws and takes input in both
browsers (`port/chromium` `d22464cef`). GTK 4's `dolly` backend is done (`feature/gdk4-dolly`
`95f3c2ff0`).

## Done when

Round 019d passes (`scripts/round.sh verdict` in `work/integrate-018`); main merges it; the tasks
the table names are closed with the round as evidence or their State says what is left; the
three agents have reported from clean committed points at 07:00.

## Closed (2026-11-25, 07:05)

Round 019d passed on `9f9653aec` and main merged it (`f905fd570`, tag `checkpoint-2026-11-25`). The tasks its table names are closed with the round, or their State says what is left (statx-automount, sigaction-nocldstop: the `gtk3` wrapper; donna-timezone; dh-41 paused). The agents reported from clean committed points:
- Ladybird, `port/ladybird` `d981e4157`, at 06:32.
- GTK 4, `feature/gdk4-dolly` `95f3c2ff0`, at 02:30.
- Blink, `port/chromium-blink` `260ff9053`, paused at 22:50.
- Chromium, `port/chromium` `fe34ac6a2`, at 07:00.

Left running: the unit `dolly-chromium-platform` (the platform stage's error census, nice 10; `touch work/chromium/build/chromium-evidence/repl-platform/stop` ends it). The 9 GB slot's queue: the chromium-ui image with `d22464cef`, then Crubit.
