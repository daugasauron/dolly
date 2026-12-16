# Ladybird on whitney: a Dolly frontend in place of Qt, no X

- STATUS: OPEN
- PRIORITY: 500
- TAGS: ladybird,whitney

## State (16 December 2026, 21:25)

Not started: the design below; first a frontend that shows one page and takes keys and the pointer.

## The owner (16 December 2026, 21:15)

"My idea was to replace Qt in ladybird with whitney, since I do NOT want to use X at all in this env,
only aretha and the mojo stack." The owner's day (cher, tasks/20261215-135440-minimal-desktop) puts a
browser on workspace 2; this is that browser.

## Design

Ladybird keeps its engine (LibWeb, painted by WebContent into shared bitmaps) apart from its
frontends (UI/Qt, UI/AppKit, UI/Android; LibWebView's ViewImplementation, and the headless view
behind `--headless`). Dolly's port builds UI/Qt (demos/ladybird/CMakeLists.txt,
LADYBIRD_GUI_FRAMEWORK Qt). A frontend of Dolly's own, UI/Dolly, in C++ on whitney's C ABI
(demos/whitney/whitney.h):
- a whitney window (whitney_open), its descriptor (whitney_fd) a notifier in Core::EventLoop;
- each painted bitmap of the view into a whitney image (whitney_image_rows), shown with whitney_blit
  over the damage (whitney_present), at the window's size (RESIZE: the view's viewport);
- records to LibWeb: KEY and TEXT as key events, POINTER and SCROLL as mouse and wheel events,
  FOCUS, CLOSE; the cursor as a `cursor WORD` ctl line;
- a flat line of chrome drawn with whitney_text: the address (Ctrl+L), back and forward by keys,
  the terminal's palette, no rounded corners (feedback: the owner's UX anchor is Neovim's);
- the clipboard as /dev/clip.
Qt (qtbase) and the X server leave the browser's closure: a smaller image, shorter builds, and no
Xsdl hop between a key and the page.

## Done when

`ladybird` opens a page in a whitney window under wm (cher) and under solo, keys and the pointer
work, Qt is not built for it; its browser test passes in Chrome and Firefox; key to light measured
against the Qt build's.
