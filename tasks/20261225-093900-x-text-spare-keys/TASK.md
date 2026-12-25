# Text beyond a US keyboard comes out wrong in an X window when the program reads its keys late

- STATUS: OPEN
- PRIORITY: 45
- TAGS: x11,input,0.1.12

`demos/desktop/test/desktop-text-browser.mjs`, Firefox, 25 December 09:35, load average about 60 (the
round's images building), input@0 at 0e47e8924 on the images of before the round: of the iroha's 47
kana typed at once into Ghostty, 15 were wrong. Chrome passed just before (36.2 s).

    typed  いろはにほへとちりぬるをわかよたれそつねならむうゐのおくやまけふこえてあさきゆめみしゑひもせす
    came   いろはにほわかよたぬるをわかよたれそつねならふこえてあくやまめみしゑひもさきゆめみしゑひもせす

Every wrong character is a later one of the same text: 7 places later in the first run of four, 9 in the
others. So the characters were not lost or mistyped: `sdlTypeText` (demos/x11/xsdl/sdl.c) gives each a
spare keycode, uses a keycode again once `SPARE_HOLD` (250 ms) has passed, and the client, which reads
the keymap as it is when it looks, looked later than that. A fixed time stands for "the client has read
it", which a loaded machine breaks.

Not measured: whether the text sent at once by 0e47e8924 makes it more frequent, and how often it
happens on a quiet machine (10 of 10 passed in both browsers on 11 December, at a load of 25 to 40).

Decided (the coordinator, 25 December), on `fix/x-spare-keys`:
- Every keycode above those a page can press is a spare key, and one gets another character only when the
  window's program has answered a `_NET_WM_PING` sent after its last press. A window that answers none
  (xterm) keeps the 250 ms.
- Text held back for a program that hangs is dropped when its window loses the keyboard. Should such a
  program wake later, the characters whose keys the next window needed come out wrong in it.
- A window manager's shortcut (Alt+Tab) waits behind text held back; a click does not. Left so: rare.

The test, 25 December, 10:36, load about 45: green on the new server in Chrome (40.7 s) and Firefox
(55.9 s), red on the old one in both (300 characters, wrong from the first). There are 116 spare keys;
the old server's text was wrong 7 to 9 characters on. Not yet run: desktop-text on a new desktop image.

Done when `demos/x11/test/x11-text-browser.mjs`, whose program reads its keys a second late, is red on the
old server and green on the new one in both browsers, and desktop-text passes on the new desktop.
