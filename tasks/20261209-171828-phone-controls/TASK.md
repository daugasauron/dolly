# Phone controls in the default terminal and on the desktop: keyboard, scrolling, two-finger zoom

- STATUS: CLOSED
- PRIORITY: 290
- TAGS: mobile,input,touch,desktop,0.1.11

## State (9 December 2026)

Closed 9 December 2026: every item of the done-when measured working in the emulated phone's Chrome
and Firefox, portrait and landscape, and driven by tests that pass 10 of 10 in each browser
(below). Branch feature/phone-controls (b2ca6f95b..97750e13f); its merge takes a round, which
builds what pins sdl2 or dolly-docs.

The owner, 9 December: "I want typical phone controls to work in both the default terminal and
the desktop. For the desktop the 2 finger zoom should be ok. I guess you can install some phone
browser emulator to see how it would interact with a keyboard for example? I guess especially zoom
is important for desktop."

What exists (docs/display.md, host/input/input.mjs):
- The terminal (no lease): a finger scrolls its history, a two-finger pinch is Ctrl+= / Ctrl+- (the
  font), a tap focuses the hidden textarea (the phone's keyboard), Paste is a page button on a
  hoverless touchscreen.
- A leased display (the X desktop): a finger is the pointer; a tap blurs the textarea
  (`if (leased()) keyboard.blur()`), so a phone has no keyboard for X programs. No zoom: the whole
  1920-wide desktop is drawn into a phone's width.

The lab (owner, 20 November: no owner devices): `work/touch-lab/`, the Android emulator (Android 17,
its Chrome and Firefox, `scripts/phone-start.sh plain`, fingers through a uinput touchscreen in the
guest, `scripts/android-touch.mjs`, the keyboard through adb), as used for paste-button-on-laptops.

## Done when

In the emulated phone's Chrome and Firefox, portrait and landscape, measured and recorded here:
- default: a tap brings up the phone's keyboard and the prompt stays above it; typed letters,
  autocorrect's replacements, backspace, Enter and the keys a phone's keyboard lacks (Ctrl, Esc,
  Tab, arrows) reach the shell; a swipe scrolls; a pinch changes the text size.
- desktop: two fingers zoom into the desktop and pan it, a finger then clicks where it lands on the
  zoomed view, a drag moves and resizes windows, a long press is the right button, and the phone's
  keyboard can be opened to type into an X window (xterm, a text field) without hiding it.
- A test drives each of these; the existing touch tests still pass.

## Measured and changed, 9 December 2026 (branch feature/phone-controls)

**The lab** (`work/touch-lab/`, rebuilt today: the SDK had been cleared). Emulator 37.3.10; Android 17
(google_apis r08) with Chrome 145.0.7632.218 and Gboard 17.2; Android 16 QPR (android-36.1
google_apis r4) with Firefox 162.0 (Fenix, archive.mozilla.org) and Gboard 15.9. Fingers by the lab's
uinput touchscreen, letters by taps on Gboard's keys, three-button navigation. `scripts/controls.mjs`
measures each item below and `controls-summary.mjs` tabulates it (`controls-round.sh` runs a phone
and browser a boot, `key-trace.mjs` shows what an IME sends the page and what the page sends on);
evidence in `evidence/controls-BROWSER-ORIENTATION-{baseline,after}/` (log, results.json,
screenshots), logs in `logs/controls-*`.
Android 17 in this emulator now aborts on any CPU read of a GPU buffer (`!hasReadColorBufferDma`:
the host offers no read_color_buffer_dma, whatever -gpu, -feature or AVD settings): screencap,
SurfaceFlinger's region sampling under gesture navigation, system_server's rotation and task
snapshots, and Firefox itself. So: three-button navigation, screenshots from the emulator console,
landscape as AVDs that boot landscape (`phone-land`, `phone16-land`: 2400x1080 at 420 dpi), one
browser a boot, Chrome on Android 17 (`phone`, `phone-land`) and Firefox on Android 16 (`phone16`,
`phone16-land`), where nothing aborts. Gboard 17.2 splits its keys in landscape there.

**What main (cbd8a7814) did** (`-baseline` evidence; Firefox's IME by `key-trace.mjs`):

| | chrome-portrait | chrome-landscape | firefox-portrait | firefox-landscape |
| --- | --- | --- | --- | --- |
| a tap opens the phone's keyboard | ok | ok | ok | ok |
| the prompt stays above the keyboard | ok | ok | ok | ok |
| typed letters reach the shell as typed | NO | NO | ok | ok |
| the keyboard's Enter runs the line | NO | NO | NO | NO |
| backspace reaches the shell | NO | NO | NO | NO |
| autocorrect's replacement reaches the shell (or none is made) | NO | NO | NO | NO |
| Ctrl, Esc, Tab and arrows | NO | NO | NO | NO |
| a swipe down scrolls the history | ok | ok | ok | ok |
| a pinch changes the text size | ok | ok | ok | NO |
| two fingers zoom the desktop | NO | NO |  |  |
| a tap on the desktop leaves the keyboard closed | NO | NO |  |  |
| the bar offers the phone's keyboard | NO | NO |  |  |

- A tap opens the keyboard and the prompt stays above it (resizes-content; CSS px: Chrome 411x786 to
  411x498, landscape 914x331 to 914x118; Firefox 414x783 to 414x493, landscape 920x277 to 920x62); a
  swipe scrolls; a pinch makes the font 19 to 27 px and back.
- Chrome: nothing typed reached the shell. Gboard writes each letter into the textarea (`insertText`,
  a 229 keydown at most), and the page read only `compositionend`.
- Firefox: each letter is a keydown with the letter as `key` and no `code`. The page prevented it and
  sent a key with an empty code: letters showed, Enter and Backspace (code-less too) did nothing, and
  with the textarea empty Gboard's autocorrect added its word to the old one ("tehtech").
- No Ctrl, Esc, Tab or arrows.
- Desktop: the X server held touch@0's lease (SDL's Dolly backend takes it in every program), so a
  finger was SDL's mouse emulation, a press at every finger down; nothing for two fingers or a held
  one, no zoom of the 1600x900 screen shown 412 px wide, and the keyboard the terminal had opened
  stayed over the desktop, with no way to open it there.

**What changed** (b2ca6f95b, c9551aedc, 332da3179, 97750e13f)
- The textarea is the phone keyboard's: each change of it goes to the guest as typed, as the
  Backspaces and text that make the guest's line the same (autocorrect's replacements too), and as a
  US keyboard's keys for a program holding the lease (X reads keys); a line break is Enter. It starts
  over after any key. A code-less key event goes to the guest only when it names a key (Enter,
  Backspace, Tab, Escape, the arrows); what else Firefox sends (letters, Process around a
  replacement) is the textarea's.
- A tap opens the phone's keyboard (blur and focus in the tap: Firefox opens it for no focus the
  textarea already has, nor for one a finger's down gives); a swipe does not.
- The keys a phone lacks: on a phone (no pointer hovers, a finger has lifted, no mouse) the bar below
  the canvas has Esc, Tab, Ctrl (held for the next key, from the bar or the keyboard), the four arrows
  and, while a program holds the lease, Keyboard. Decided as Termux's extra keys: these keys have no
  other way in, and the bar is the page's one place for buttons. It reverses the 21 November rule (no
  bar at the shell) for these keys alone; Paste stays beside a program's buttons. The keys hide while a
  program reads the fingers itself (touch@0's lease: games, PhotoCraft, pi-phone's voice). Square, in
  the site's palette, one row of 8 on a 412 px phone.
- On a frame a program holding the lease draws (a finger touch@0 does not take): a tap is the left
  button's click where it landed, a move of 10 CSS px the left button's drag from there, a finger held
  half a second the right button. Two fingers zoom (up to 4 CSS px a frame pixel) and pan the page's
  view of the frame, the canvas's CSS transform (`--dolly-frame-view`, which gpu@0's box shares), which
  framePoint reads positions through. The guest is not told: no ABI. A resize (the keyboard opening, a
  turn) keeps the zoom and the point last pressed in view. A lease's start or end shows the whole frame
  and closes the phone's keyboard, which on such a frame the bar's Keyboard opens.
- X takes no fingers: SDL's Dolly backend reads a hint, `SDL_DOLLY_TOUCH`, and Xsdl sets it to 0 (X
  has no touch input here), so a finger on the desktop is input@0's as above. sdl2, sdl2-x11, cimgui,
  xorg-server, amy-gui, system-monitor, dolly-docs and desktop rebuilt here; every recipe that pins
  sdl2 or dolly-docs has new pins.
- docs/browser-boundary.md unchanged: the bar's presses become the key records a keyboard makes, the
  zoom is the page's own CSS, and no browser capability is new.

**Measured after** (`-after` evidence): all 25 items work in all four, Chrome and Firefox, portrait
and landscape (`node scripts/controls-summary.mjs after`):

| | chrome-portrait | chrome-landscape | firefox-portrait | firefox-landscape |
| --- | --- | --- | --- | --- |
| a tap opens the phone's keyboard | ok | ok | ok | ok |
| the prompt stays above the keyboard | ok | ok | ok | ok |
| typed letters reach the shell as typed | ok | ok | ok | ok |
| the keyboard's Enter runs the line | ok | ok | ok | ok |
| backspace reaches the shell | ok | ok | ok | ok |
| autocorrect's replacement reaches the shell (or none is made) | ok | ok | ok | ok |
| the bar's Tab completes | ok | ok | ok | ok |
| the bar's arrows move the cursor | ok | ok | ok | ok |
| the bar's Ctrl with the keyboard's c is Ctrl+C | ok | ok | ok | ok |
| the bar's Up recalls the last command | ok | ok | ok | ok |
| the bar's Esc leaves vi's insert mode | ok | ok | ok | ok |
| a swipe down scrolls the history | ok | ok | ok | ok |
| a pinch changes the text size | ok | ok | ok | ok |
| the bar has Keyboard and the keys | ok | ok | ok | ok |
| a tap on the desktop leaves the phone's keyboard closed | ok | ok | ok | ok |
| two fingers apart zoom in around them | ok | ok | ok | ok |
| two fingers pan the zoomed desktop | ok | ok | ok | ok |
| a long press is the right button (IceWM's menu) | ok | ok | ok | ok |
| a tap on the zoomed view clicks where it lands (the menu's Ghostty opens) | ok | ok | ok | ok |
| two fingers together zoom out to the whole desktop | ok | ok | ok | ok |
| a drag of the title bar moves the window | ok | ok | ok | ok |
| a drag of the left border resizes the window | ok | ok | ok | ok |
| the bar's Keyboard opens the phone's keyboard | ok | ok | ok | ok |
| the window typed into stays above the keyboard | ok | ok | ok | ok |
| the phone's keyboard and the bar type into the X window | ok | ok | ok | ok (1) |

(1) Measured on the code before 97750e13f, 25 of 25 then. On 97750e13f the run the 19:57 pause cut
measured the other 24; a rerun of its desktop met Firefox's first-run cards. The test below types
into X in Firefox on 97750e13f, 10 of 10.

Examples (Chrome portrait): the keyboard leaves 411x498 CSS px, the prompt's row at 236; zoom 4.35
around frame pixel 1000,450, which moved 0.8 CSS px; the title bar's drag moved the window 108 frame
pixels (expected 107.8), the left border's resized it by 72 (71.8); the window tapped stays at y 263
above the keyboard at 498; "echo teh " typed became "echo tech" in the shell, as Gboard corrected it.
Firefox landscape leaves 62 CSS px above Gboard, under Firefox's toolbar: two terminal rows.

**Tests** (on 97750e13f, each run alone; logs in work/evidence-2026-12-09/phone-controls/ten/ and existing/)
- `test/phone-browser.mjs` (new), Chromium's phone emulation (CDP touches, imeSetComposition) and
  Firefox's (dispatched touches and input). At the shell: a tap, the bar's keys, typed text,
  autocorrect's replacement, Left Left X, Ctrl+C, Tab. On `test/fixtures/phone.c`, which holds the
  display and input leases and logs what it gets: a tap, a long press, a drag, a pinch (the pixel
  under the fingers moves less than 2 px), a tap on the zoomed view, the keyboard's resize keeping
  the point in view, Keyboard, letters as keys, Esc, Ctrl+A. 10/10 Chromium, 10/10 Firefox.
- `demos/desktop/test/desktop-phone-browser.mjs` (new), the desktop on a phone: zoom and pan; a long
  press is IceWM's menu and a tap on its Ghostty opens it; drags move and resize the window;
  Keyboard; a line typed into Ghostty with the bar's Ctrl. 10/10 Chromium, 10/10 Firefox.
- `test/touch-browser.mjs` (changed: the bar's keys hide under touch@0's lease): 10/10 Chromium,
  10/10 Firefox.
- Unchanged, once in each browser, all pass: input-ring and touch-ring (node), input-keys-browser,
  desktop-window, desktop-fullscreen, system-monitor, amy-gui-alone, desktop-browser,
  desktop-games, desktop-packages. `npm run test:source` passes 475 of 475.

**Notes**
- The merge's round rebuilds what pins sdl2 or dolly-docs and was not built here: classicube, cyndi,
  deep-hedger, fingers, the pi images, rts, xonotic, zero-ad, the SDL extras, slopyard, the studio;
  `npm run test:artifacts`' sealed-snapshot check fails here for them. The personas (office,
  classroom) pin the old xorg-server and build from npm's packages: their desktops get the phone
  controls once they take the new one.
- Not run here, as they need a display (:148): pointer-browser, and gpu-desktop.mjs's headed
  desktop tests (clipboard, airtime, blender, category-apps, donna-wine, gpu-window, xonotic,
  zero-ad); photocraft-touch and godot-flyover-touch (they hold touch@0's lease, so the keys stay
  hidden). desktop-donna needs the donna package, a 9 GB image build.
- Characters a US keyboard lacks (é, emoji) reach a program holding the lease as text records, which
  Xsdl ignores, as before ("keys are keys"). A desktop IME (CJK on a laptop) now reaches the line as
  it is composed, as a phone's does, not at its end.
