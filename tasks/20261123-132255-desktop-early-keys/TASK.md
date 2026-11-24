# Desktop: keys typed as Ghostty's greeting appears are lost, and PCManFM's desktop shows no launchers

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: bug,x11,desktop,0.1.9

Found by the X11 desktop agent's snappiness work (2026-11-23, feature/x11-rice, the input-thread build):
- Keys typed the moment Ghostty's greeting appears reach nobody. Typing 2.6 s after the start
  works. The same happens with adaptive polling, so it is not the input thread's doing;
  PCManFM's desktop mode is the suspect, not confirmed. The desktop test waits a second there
  meanwhile.
- PCManFM's desktop (`pcmanfm --desktop`) draws the wallpaper and the select box, but not the
  launchers in `~/Desktop`.
- An idle desktop publishes one frame a second, not yet traced (IceWM's clock is the suspect).

## Findings (the X11 desktop agent, 2026-11-23)

- Reproduction: `demos/desktop/test/desktop-browser.mjs` without its `delay(1000)` after
  Ghostty's window shows: the command typed then never appears. Typed 2.6 s after Super+Enter
  it does. Both browsers, input thread and polling alike. Before `pcmanfm --desktop` replaced
  `icewmbg` the test typed at once and passed.
- A window that opened under a still pointer shows its cursor only at the next move (the
  page's cursor stays the arrow over Ghostty): the same moments, perhaps the same cause.
- The launchers: `~/Desktop/*.desktop` exist and `desktop-items-0.conf` names the folder;
  PCManFM logs only "The directory '~/Templates' doesn't exist". Its file manager windows list
  folders, so libfm's folder jobs run.
- The idle frame: 30 frames in 30 idle seconds, with no window open
  (`build/rice-evidence/idle.mjs`), in every input variant.

## Done when

A key typed as soon as Ghostty's greeting shows arrives, without the test's wait. The desktop's
launchers show on PCManFM's desktop. Both are checked in the desktop test in Chromium and Firefox.

## Closed (2026-11-23, feature/x11-rice)

- No key was lost: the test was wrong. It took Ghostty for started when the accent colour
  showed where its window opens, and the desktop's Packages launcher is of that colour and
  stands there: the test typed before Ghostty existed. A burst of 100 keys typed 1.5 s after
  Super+Enter, as the window shows, arrives whole (`build/rice-evidence/shots/chromium-21c-second.png`
  in the agent's tree). The test now waits for the greeting's words and types at once, without
  its `delay(1000)`.
- The launchers show at the desktop's start on the build of 9a39e5c25 and the test asserts the
  first one's icon. On two builds before the server's second copy (4a8c8dbc6) a screenshot
  8 s after the start had none, and a click anywhere or an expose showed them; why they came
  late there is not established.
- Both pass in Chromium and Firefox (`demos/desktop/test/desktop-browser.mjs`).
- The idle frame a second is not traced; it stays in `tasks/20261121-050403-x11-rice`.
