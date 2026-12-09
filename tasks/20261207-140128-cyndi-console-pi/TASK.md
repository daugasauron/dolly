# cyndi's console: Pi's bash fails ("Dolly does not support detached processes"), copy, paste and the cursor

- STATUS: CLOSED
- PRIORITY: 270
- TAGS: cyndi,pi,terminal,0.1.11

## State (9 December 2026, 16:15)

Fixed on `fix/cyndi-console` (0fa46d105, 087dd4060, caae56244), not merged. The owner, 9 December,
on the deployed v0.1.10: "the cursor is off and when I try to install pi and login on the deployed
version I get 'invalid token'"; 7 December, on round 10: copy, paste, the cursor, and Pi's bash
("Dolly does not support detached processes").

- "invalid token" is OpenRouter's answer for an expired key, not the console's input. Reproduced
  on https://slopshare.dev/v0.1.10/cyndi-sales/ (Chromium): console, `amy install pi-dolly`, `pi`,
  `/login`, Sign in with an API key, OpenRouter, the key of `~/.openrouter` pasted with
  Ctrl+Shift+V. Pi saved it, and the first prompt answered `Error: 401: {"message":"API key
  expired.", ... "WWW-Authenticate":"Bearer error=\"invalid_token\", error_description=\"API key
  expired\""}`. openrouter.ai gives that key the same 401 without Dolly (curl), and the SHA-256 of
  the key Pi stored in `~/.pi/agent/auth.json` equals that of `~/.openrouter`. A dummy key pasted
  into Pi's /login and into `pi-key`'s hidden prompt (secretenv) arrived byte for byte in Chromium
  and Firefox. Owner: a new OpenRouter key (`~/.openrouter`, 8 December, has expired). Ctrl+V sends
  ^V there, as in Dolly's terminal (Pi: paste an image; slop: the next key literally);
  Ctrl+Shift+V pastes.
- The cursor (fixed): a cell was `igCalcTextSize("M")` wide, which ImGui rounds up to a whole
  pixel (7) while the font advances 6.78. Each run of text started on the 7-pixel grid and its
  letters drifted from it: on v0.1.10 the cursor after 60 keys at the prompt (column 79) sat 17
  pixels, two and a half cells, right of the last letter, and each colour change jumped the same
  way (the gap before Pi's own cursor). A cell is now the font's advance, backgrounds and the
  cursor on whole pixels: 1 pixel, the letters' own spacing, at column 79.
- Paste (fixed): the console wrote to the non-blocking pseudo-terminal and dropped what its 4 KiB
  input did not take: on v0.1.10 a 16 KB paste kept the first 4,096 bytes. The rest now goes at the
  next frames (16,290 bytes arrive, the same SHA-256). Cmd+V pastes as Ctrl+Shift+V does (checked
  with the paste event a Mac's browser sends after Cmd+V).
- Copy (new): a drag selects as Ghostty's gestures do, a double click a word and a triple click a
  line (measured), drawn as Dolly's terminal draws a selection, and the release copies the text to
  the page's clipboard (clipboard@0, inside the press's user activation). Ctrl+Shift+C stays the
  page's (docs/display.md): while cyndi shows, it copies the hidden terminal's selection, if any.
- Pi's bash in the owner's path: on v0.1.10, Pi from `amy install pi-dolly` in cyndi-sales's
  console loads dolly-tools.js and `!cyndi cells` runs (deployed site); the "detached processes"
  error of 7 December did not come back, and the test's scripted model drives the notebook
  through Pi's shell tool.
- Test: `demos/cyndi/test/cyndi-console-browser.mjs` (out of cyndi-browser.mjs; both use
  `window.mjs`) follows the owner's path in cyndi-sales: the cursor's cell after 60 keys,
  `amy install pi-dolly` in the console, Pi's shell tool adding and running a cell for a scripted
  model, `/login` with a dummy key pasted that `auth.json` holds byte for byte, a drag's and a
  double click's copy and a 16 KB paste. Keys typed before Pi has the terminal reach it as the
  terminal's cooked line, its Enter a line feed that Pi takes for Shift+Enter: the test types
  once Pi's screen shows (a first wait that took a line of text for Pi's rule failed so in
  Firefox). Ten runs alone per browser
  on caae56244 passed: Chromium 62-66 s, Firefox 62-70 s (`work/evidence-2026-12-09/cyndi-console/runs-console/`),
  and so did cyndi-browser.mjs (the session and cyndi-sales tests,
  unchanged but for the helpers they now import): Chromium 165-226 s, Firefox 180-240 s
  (`runs-cyndi/` there).

Done when, in cyndi-sales on both browsers, Pi installed from the console runs a bash command and
drives the notebook, text copies out of and pastes into the console, and the cursor sits where the
next character goes: so on the branch; closes once merged.

Left:
- The analyst persona (`demos/personas/analyst`) pins cyndi's published recipe; it takes the fix
  with the next release's packages.

## Closed, 9 December 2026

Merged into main at 3f455c2eb (16:15), cyndi-sales repinned for the recipe both sides changed (main's
X11 SDL pins, the console's source). The images of that combination build in the next round, whose
suites run both cyndi tests. "invalid token" needs no code: a new OpenRouter key from the owner.
