# Phone controls in the default terminal and on the desktop: keyboard, scrolling, two-finger zoom

- STATUS: OPEN
- PRIORITY: 290
- TAGS: mobile,input,touch,desktop,0.1.11

## State (9 December 2026)

Open. The owner, 9 December: "I want typical phone controls to work in both the default terminal and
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
