# X11 desktop, owner 2026-11-24: open icons on double click, IceWM menu hover, window buttons, keys the browser takes

- STATUS: CLOSED
- PRIORITY: 170
- TAGS: bug,x11,0.1.9

The owner, after trying the desktop on `feature/x11-rice` 22f86d639 ("It's great, a lot better"):

1. "I want to remove the button thats like 'execute in terminal' when double clicking an icon on
   the desktop. Double clicking an icon on the desktop should just open them."
2. "The background hover in the IceWM menu on the top left doesn't work, it always highlights the
   top item regardless where the mouse pointer is." (a defect)
3. "I want to add a fullscreen/minimize/close button to the windows similar to classic windows."
4. "Go through all the keybindings.. It's quite tricky with things that are captured by the
   browser, like esc, F11. Go through all the keybindings and remove the ones that the browser
   will capture before."

Given to the X11 desktop agent (`feature/x11-rice`); its own task carries the work.

## State (2026-11-24, 21:20)

All four done on `feature/x11-rice` (`f04d81113`, `f37e6a578`, `6a4e61f39`); served on 9061. The
desktop test passed three runs in each browser, the x11 and amy-gui-alone tests in both.
1. libfm's `quick_exec=1`: a double click opens the icon.
2. IceWM's `MenuMouseTracking=1`; the test hovers the third item.
3. Minimize, maximize/restore and close on every title bar, flat and square in the site's yellow.
4. Every desktop key is Ctrl+Alt with a letter, digit or Enter, each measured with real key
   presses to reach the page in Chrome and Firefox; Super and IceWM's other 67 keys are off;
   Ghostty copies with Ctrl+Insert (the page keeps Ctrl+Shift+C). The table is in
   `demos/desktop/README.md`. Keys the operating system takes are avoided by its defaults, not
   measured.

In round 019d (checkpoint `20261124-122054-checkpoint-1124`); close when it passes.

## Done when

On the desktop in Chromium and Firefox: a double click opens a desktop icon without a prompt; the
IceWM menu highlights the item under the pointer (a test hovers the third item); every window has
minimize, maximize and close on its title bar in the rice's look; every binding in the desktop's
README reaches the page in both browsers (a test sends each one), and none the browser takes
first remains.

## Closed (2026-11-25)

Round 019d passed on `integrate/0.1.9` `9f9653aec` (`scripts/round.sh verdict` in `work/integrate-018`: seed, images, the compiler's fixed point, lint, the suites in Chromium and Firefox with every demo, and the GPU stage), merged into main at `f905fd570`, tag `checkpoint-2026-11-25`. All four requests are in main; the desktop test (the menu hovers the third item, each key of the README's table) passed in Chromium and Firefox in the round.
