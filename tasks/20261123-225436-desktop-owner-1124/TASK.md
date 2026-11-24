# X11 desktop, owner 2026-11-24: open icons on double click, IceWM menu hover, window buttons, keys the browser takes

- STATUS: OPEN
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

## Done when

On the desktop in Chromium and Firefox: a double click opens a desktop icon without a prompt; the
IceWM menu highlights the item under the pointer (a test hovers the third item); every window has
minimize, maximize and close on its title bar in the rice's look; every binding in the desktop's
README reaches the page in both browsers (a test sends each one), and none the browser takes
first remains.
