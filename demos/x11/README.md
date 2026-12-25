# X11

The X Window System on Dolly's display: X.Org's server and clients, built
inside Dolly from their release archives, with programs in windows of their
own under a stock window manager.

## Images

- `xorg-server`: Xsdl, the X server in Dolly's display, with xkbcomp and keyboards.
- `pixman`: the pixel library the X server draws with.
- `libxkbfile`: X.Org's library of XKB keymap files.
- `libxfont2`: libXfont2, the X server's font library: PCF and BDF fonts.
- `libmd`: libmd, the BSD message digests (MD5, SHA-1, SHA-2, SHA-3).
- `xkbcomp`: the XKB keymap compiler the X server runs.
- `xkeyboard-config`: the keyboard descriptions xkbcomp reads, with the evdev rules.
- `twm`: twm, the Tab Window Manager.
- `xclock`: xclock, the Athena clock.
- `xeyes`: xeyes, the eyes that follow the pointer.
- `x11-clipboard`: X's CLIPBOARD selection and the page's clipboard as one.
- `x11-locale`: Xlib's locale data: locales, encodings and compose sequences.
- `xterm`: xterm, the terminal emulator for X, with a shell on a pseudo-terminal.
- `xdotool`: the pointer, keys and windows of the X server from the command line.
- `x11-build`: A build stage: the `x11-libs` package and Python, for X's programs.
- `x11-libs`: X's client libraries, Xlib to libxcb and the Athena widgets, static.
- `xcb-util`: The X client libraries Qt's xcb platform links beyond x11-libs.
- `libxkbcommon`: libxkbcommon and libxkbcommon-x11, the keymaps Qt's xcb reads.
- `x11-window`: A program's window on the X server, for a platform drawing on the page.

The X session is the `desktop` image ([desktop](../desktop/README.md)): the server, IceWM and
`x11-clipboard`, whose browser's paste reaches the focused X program as its Ctrl+V, and a text an
X program copies is the browser's. twm, xclock, xeyes and xterm are packages.
`kill $(cat /tmp/.X0-pid)` ends the server, and the page's shell is back.

## How it is built

- [`Dollyfile-x11-libs`](Dollyfile-x11-libs): xorgproto, xtrans, xcb-proto,
  libXau, libxcb, libX11, libXext, libXrender, libXfixes, libXi, libICE,
  libSM, libXt, libXmu, libXpm and libXaw, unchanged, by a Makefile that
  states what their configure scripts would find, and libXrandr, libXcursor,
  libXdamage, libXcomposite and libXinerama, which GTK links, by a script;
  xcb's protocol code is written by xcb-proto's generator in Dolly's Python.
  Static libraries and pkg-config files: `pkg-config --libs xaw7` names what
  to link.
- pixman, libxkbfile, xkbcomp, libmd and libxfont2 are packages, each built by
  upstream's Meson or by a Makefile that states what its configure script would
  find; xkeyboard-config's package writes its evdev rules with its own
  generator. [`Dollyfile-xcb-util`](Dollyfile-xcb-util) writes libxcb's
  extension libraries with the same generator from x11-libs' sources and
  compiles the xcb-util libraries as their Makefiles list them;
  [`Dollyfile-libxkbcommon`](Dollyfile-libxkbcommon) is 1.9.2, the last
  release that Berkeley Yacc builds (1.10 asks for GNU Bison), by its Meson.
  [`Dollyfile-xorg-server`](Dollyfile-xorg-server) builds
  xorg-server 21.1.26 by upstream's Meson on them.
- The server is Xsdl, the kdrive server in an SDL window, which xorg-server
  had until 2009 (commit 52bc6d94, "kdrive: Purge Xsdl"). [`xsdl/sdl.c`](xsdl/sdl.c)
  is that driver ported to SDL 2 and to today's kdrive, and
  [`xorg-server-xsdl.patch`](xorg-server-xsdl.patch) puts it back in the
  build as `-Dxsdl=true`. It knows nothing of Dolly: the `sdl2` package draws
  it into the display lease. The screen is a surface of the server's own, with
  red in a pixel's third byte as X clients expect (IceWM's image loaders write
  no other); damage is copied from it to the window's surface, red and blue
  swapped in each word for Dolly's driver, whose window is red first (SDL's
  blit, which takes channels apart by mask, was a third of the server's
  time), at most once every 16 ms. A window whose client marks its
  frames on its extended sync counter (GTK 3 and 4) is copied once a frame has
  ended, at most 250 ms after it began, and the client is then sent
  `_NET_WM_FRAME_DRAWN`, as a compositor does. SDL's events are read when the
  server wakes, at least every 8 ms, and SDL's scancodes become the evdev
  keycodes of the default keymap (`us`, `pc105`). Text that keymap cannot type
  (é, an emoji, CJK, an input method's composition) goes as xdotool types it:
  each character's keysym is bound to a spare keycode, one of the 116
  above SDL's keys, which is pressed and let go. A key whose
  text in the page is such text goes as that text, and a character's key that
  typed nothing there (a dead key, a key an input method took) goes not at all.
  A client reads a binding when it next looks a key up, so a key keeps its
  keysym until the client has answered a `_NET_WM_PING` sent after its last
  press, or for 250 ms if its window answers none (xterm); more new characters
  at once wait for that. The server's keyboard takes
  SDL's, with its keymap, before any client connects. Otherwise the first key
  made XKB announce a new keyboard, and IceWM grabbed its keys again while a
  chord came, which went unseen. The pointer is SDL's
  cursor, the page's own: the server draws none into its screen, so a motion
  alone is no frame (it was one whole frame a motion until 2026-11-21), and a
  client's font cursor (the I-beam, the hand, the resize arrows) is the page's
  cursor of that shape. The server takes no fingers (`SDL_DOLLY_TOUCH` 0): X
  has no touch input here, and on a touchscreen the page's taps, long press and
  zoom are its pointer. Of the motions read at one waking the server tells its
  clients the last. While a game has asked for its pointer grab, it goes as a
  delta from the one before: the game may have warped the server's pointer,
  and reading raw motion it reads the mouse's motion, where the pointer's
  position read as motion spun its view. Otherwise it goes where the page's
  pointer is, so the first press after a game is where the cursor shows. A
  game's pointer grab, which confines the pointer to its window (SDL's
  relative mouse mode and window grab), holds from a press in that window to
  a press outside it, which goes where it lands, such as the title bar's close
  button. While it holds, the page's pointer is captured (input@0's pointer
  lock, the press being the gesture the browser needs), and the server's
  pointer moves by the mouse's motion: the view turns as the mouse moves and
  stops when it stops. The capture ends when the game lets go, or when the
  browser ends it with its Escape, which ends the grab too, and the server's
  pointer goes where the browser shows its pointer again, where the capture
  began; a press in the window takes the pointer again. X tells a grab's client
  of no such end, so the root window's `_DOLLY_POINTER_CAPTURE` is 1 while the
  capture lasts and 0 after. While it has the keyboard
  it clears `ISIG` on the terminal it was started at, as kdrive's Linux
  keyboard driver sets its console raw: Ctrl+C is a key of the window under
  the pointer, where it interrupts a shell's command, and no signal to the
  server, which it ended until 2026-11-13.
- [`xorg-server-dolly.patch`](xorg-server-dolly.patch): `Popen` and `Pclose`, with which the server runs xkbcomp for its
  keymap, use libc's `popen`, since Dolly has no `fork`; and the null
  functions the server installs as casts of `NoopDDA(void)` are functions of
  their pointers' types: WebAssembly traps on a call through a pointer of
  another signature (a pointer control, two colormap operations, a resource
  type, block and wakeup handlers). A passive grab that freezes the pointer freezes the
  keyboard with it until its client lets the pointer go: after a window manager's click to focus
  (IceWM's), the keys typed at once reach the window it focuses, as where the manager answers
  before the next key.
- [`Dollyfile-xterm`](Dollyfile-xterm): xterm 412 over NetBSD's terminfo,
  without the Tektronix window, graphics or Xft. It runs in its own slave mode
  (`-S`): [`xterm-pty.c`](xterm-pty.c), installed as `xterm`, opens the
  pseudo-terminal, starts upstream's program (`/usr/libexec/xterm`) on the
  master and the shell, or the command after `-e`, on the slave.

## Programs of the page

Godot and PhotoCraft, which draw on the page through `display@0` and
`input@0`, open windows of their own here: `amy install godot-editor`
or `amy install photocraft` in xterm, then
`godot-editor -e --path DIRECTORY` or `photocraft
/usr/share/photocraft/pictures/great-wave.jpg`. Where `DISPLAY` names an X
display (`:0`, which only this image sets) their platforms open the window through
[`x11-window`](x11-window/x11-window.h): a static library over Xlib whose
records are `input@0`'s, keys named as a browser names them, so a platform
reads an X window with the code that reads the page; its relative pointer is
the game's grab above, motion read while `_DOLLY_POINTER_CAPTURE` is 1 and
the pointer warped back to the window's centre. Their frames are drawn
on `gpu@0` into a texture, read back and put in the window with `XPutImage`,
only the rows and columns that changed since the last frame, as the core protocol has no other way here (no GLX, DRI or MIT-SHM); twm
frames, moves and closes the windows (Delete asks the program to close).
x11-window's clipboard is X's CLIPBOARD selection as text, which a thread of
its own serves, so the Craft apps copy and paste as X programs do, and
`x11-clipboard` makes it the page's; Godot's is still `clipboard@0`'s, which
`x11-clipboard` holds on the desktop: its own there.

## Limits

- One screen of 1600x900, depth 24, which the page scales to the canvas. No
  GLX, DRI, MIT-SHM, XDMCP or TCP: clients connect at `/tmp/.X11-unix/X0`.
- A key that types a US keyboard's character is a key: X maps it with its own
  US layout, whatever the page's layout types (a German page's Z is X's Y).
- A program that hangs with more different characters typed at once than there
  are spare keycodes holds the keyboard until another window is clicked.
- Fonts are the server's built-in `fixed` and `cursor`; twm's Helvetica falls
  back to `fixed`.
- Xlib's locale data is the `x11-locale` package, which the desktop installs: without it,
  clients say the locale is not supported and run in C, and xterm opens no input method.

Tests: the packages' installs ([`test/amy-cases.json`](test/amy-cases.json)); text read late
([`test/x11-text-browser.mjs`](test/x11-text-browser.mjs)); the session, the
desktop's ([`test/`](../desktop/test/)).
